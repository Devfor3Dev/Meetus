"""
Étapes du pipeline. Chacune lit en BDD, fait son traitement et écrit le résultat.
Comme elles sont idempotentes, si vous relancez une étape après une nuit où ça a planté,
vous retombez exactement sur le même état sans rien casser.
"""

from __future__ import annotations

from datetime import timedelta

from django.conf import settings
from django.contrib.auth import get_user_model
from django.db import transaction
from django.utils import timezone

from feed.models import Impression, ProfileStats
from intelligence import metrics as ml_metrics  # noqa: F401  (gini est utilisé via monitoring)

from . import monitoring, pipeline, quality, rollup, selectors
from .models import Event, MetricSnapshot, ProfileDailyStats

User = get_user_model()
ROLLUP_WINDOW_DAYS = 3  # une décision peut arriver le lendemain de l'impression


def reconcile_counters(ctx: dict) -> dict:
    truth = selectors.impression_truth()
    stored = {pk: (v, l) for pk, v, l in ProfileStats.objects.values_list("user_id", "views", "likes_received")}
    issues, fixes = quality.check_counter_drift(stored, truth)
    with transaction.atomic():
        for uid, (views, likes) in fixes.items():
            ProfileStats.objects.update_or_create(user_id=uid, defaults={"views": views, "likes_received": likes})
    ctx.setdefault("issues", []).extend(issues)
    return {"profiles": len(truth), "corrected": len(fixes)}


def daily_rollup(ctx: dict) -> dict:
    total = 0
    for day in selectors.recent_days(ROLLUP_WINDOW_DAYS):
        imps, evs = selectors.rollup_inputs(day)
        counts = rollup.aggregate(imps, evs)
        with transaction.atomic():
            ProfileDailyStats.objects.filter(day=day).delete()
            ProfileDailyStats.objects.bulk_create(
                [ProfileDailyStats(shown_id=uid, day=d, **c.as_dict()) for (uid, d), c in counts.items()]
            )
        total += len(counts)
    return {"days": ROLLUP_WINDOW_DAYS, "rows": total}


def quality_checks(ctx: dict) -> dict:
    now = timezone.now()
    rows = selectors.impression_check_rows(now - timedelta(days=2))
    lags = [
        (received - occurred).total_seconds()
        for received, occurred in Event.objects.filter(source="app", received_at__gte=now - timedelta(days=1)).values_list("received_at", "occurred_at")
    ]
    decided = [r for r in rows if r.decision]
    issues = quality.run_checks(
        quality.check_impressions(rows),
        quality.check_event_lag(lags),
        quality.check_freshness(selectors.last_event_at(), now),
        quality.check_label_balance(sum(r.decision in ("like", "super_like") for r in decided), len(decided)),
    )
    ctx.setdefault("issues", []).extend(issues)
    return {"impressions_checked": len(rows), "issues": len(issues), "errors": sum(i.severity == "error" for i in issues)}


def metrics_snapshot(ctx: dict) -> dict:
    now = timezone.now()
    day = now.date()
    since = now - timedelta(days=7)

    week = Impression.objects.filter(shown_at__gte=since)
    views: dict[int, int] = {}
    likes: dict[int, int] = {}
    decided = liked = explore = total = 0
    for shown_id, decision, policy in week.values_list("shown_id", "decision", "policy"):
        total += 1
        views[shown_id] = views.get(shown_id, 0) + 1
        explore += policy == "explore"
        if decision:
            decided += 1
            if decision in ("like", "super_like"):
                liked += 1
                likes[shown_id] = likes.get(shown_id, 0) + 1

    eligible = {
        pk: joined for pk, joined in User.objects.filter(is_active=True, profile_complete=True).values_list("pk", "date_joined")
    }
    first_shown = dict(ProfileStats.objects.filter(user_id__in=eligible).values_list("user_id", "first_shown_at"))
    starved = monitoring.starved_profiles(eligible, first_shown, now)

    values = {
        "exposure_gini_7d": monitoring.exposure_gini(views),
        "top_decile_exposure_share_7d": monitoring.top_decile_share(views, likes),
        "like_rate_7d": monitoring.rate(liked, decided),
        "decision_rate_7d": monitoring.rate(decided, total),
        "explore_share_7d": monitoring.rate(explore, total),
        "impressions_7d": float(total),
        "starved_profiles": float(len(starved)),
    }
    for name, value in values.items():
        MetricSnapshot.objects.update_or_create(day=day, name=name, defaults={"value": float(value), "details": {"starved_ids": starved[:50]} if name == "starved_profiles" else {}})
    return {k: round(v, 4) for k, v in values.items()}


def retention(ctx: dict) -> dict:
    """
    Supprime les vieux events bruts.
    Par contre, on garde les stats agrégées (`ProfileDailyStats`, `MetricSnapshot`) et les logs d'affichage : ça nous suffit largement pour le train et le suivi,
    et en plus ça stocke moins de données perso.
    """

    cutoff = timezone.now() - timedelta(days=settings.ANALYTICS_EVENT_RETENTION_DAYS)
    deleted = 0
    while True:
        ids = list(Event.objects.filter(received_at__lt=cutoff).values_list("pk", flat=True)[:5000])
        if not ids:
            break
        deleted += Event.objects.filter(pk__in=ids).delete()[0]
    return {"deleted": deleted, "cutoff": cutoff.date().isoformat()}


def train_affinity(ctx: dict) -> dict:
    """
    Lance le train chaque semaine, mais seulement si les checks de qualité n'ont remonté aucune erreur.
    """
    if quality.has_errors(ctx.get("issues", [])):
        return {"skipped": "anomalies de données de gravité error : entraînement suspendu"}
    from intelligence import training_service

    return training_service.train_affinity_model()


NIGHTLY = [
    pipeline.Stage("reconcile_counters", reconcile_counters),
    pipeline.Stage("daily_rollup", daily_rollup),
    pipeline.Stage("quality_checks", quality_checks),
    pipeline.Stage("metrics_snapshot", metrics_snapshot),
    pipeline.Stage("retention", retention),
]
WEEKLY = [
    pipeline.Stage("quality_checks", quality_checks, critical=True),
    pipeline.Stage("train_affinity", train_affinity),
]
PIPELINES = {"nightly": NIGHTLY, "weekly": WEEKLY}
