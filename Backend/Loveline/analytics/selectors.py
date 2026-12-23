"""
Chargement des données pour le pipeline : on récupère les lignes depuis la BDD pour les transformer en objets simples,
histoire que le reste du code puisse les traiter facilement.
"""
from __future__ import annotations

from datetime import date, datetime, timedelta

from django.db.models import Count, Q
from django.utils import timezone

from feed.models import Impression
from intelligence.ranking import FEATURES_VERSION

from . import datasets, quality, rollup
from .models import Event


def training_rows(since: datetime | None = None) -> list[datasets.TrainingRow]:

  """
  Les affichages qui ont reçu soit like ou pass, avec leurs features qui sont enregistrées.
  """

  # On vire les affichages boostés ou prioritaires (super like reçu) de l'entraînement : ça fausse le classement normal.

    qs = Impression.objects.exclude(decision="").exclude(decided_at__isnull=True).exclude(boosted=True).exclude(policy="priority")
    if since:
        qs = qs.filter(shown_at__gte=since)
    return [
        datasets.TrainingRow(
            impression_id=i.pk, viewer_id=i.viewer_id, shown_id=i.shown_id, shown_at=i.shown_at, policy=i.policy,
            propensity=i.propensity, position=i.position, features=i.features or {}, liked=i.decision in ("like", "super_like"),
        )
        for i in qs.iterator(chunk_size=2000)
    ]


def impression_check_rows(since: datetime) -> list[quality.ImpressionCheckRow]:
    return [
        quality.ImpressionCheckRow(i.pk, i.position, i.policy, i.propensity, i.features or {}, i.shown_at, i.decision, i.decided_at)
        for i in Impression.objects.filter(shown_at__gte=since).iterator(chunk_size=2000)
    ]


def rollup_inputs(day: date) -> tuple[list[rollup.ImpressionRow], list[rollup.EventRow]]:

    imps = [
        rollup.ImpressionRow(shown_id, day, decision)

        for shown_id, decision in Impression.objects.filter(shown_at__date=day).values_list("shown_id", "decision")
    ]
    evs = []

    for subject_id, kind, payload in Event.objects.filter(
        occurred_at__date=day, type__in=["video_play", "video_complete", "photo_view", "profile_open"], subject__isnull=False
    ).values_list("subject_id", "type", "payload"):
        evs.append(rollup.EventRow(subject_id, day, kind, int(payload.get("dwell_ms", payload.get("watched_ms", 0)) or 0)))
    return imps, evs


def impression_truth() -> dict[int, tuple[int, int]]:
    """
    Les vraies valeurs recomptées depuis les logs : profil -> (nombre de vues, nombre de likes).
    """

    rows = Impression.objects.values("shown_id").annotate(v=Count("id"), l=Count("id", filter=Q(decision__in=["like", "super_like"])))
    return {r["shown_id"]: (r["v"], r["l"]) for r in rows}


def last_event_at() -> datetime | None:
    last = Event.objects.order_by("-received_at").values_list("received_at", flat=True).first()
    return last


def recent_days(n: int, today: date | None = None) -> list[date]:
    today = today or timezone.now().date()
    return [today - timedelta(days=i) for i in range(n)]
