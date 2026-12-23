"""
Checks de qualité sur les données : vous leur passez des lignes brutes et ils vous renvoient les anomalies trouvées.

Bon en vrai, entraîner un modèle sur des données cassées est pire que de ne pas avoir de modèle du tout,
parce que tout a l'air normal alors que c'est faux.
On lance ces checks chaque nuit avant le train, et on garde le résultat dans `PipelineRun.issues`.
Si ça remonte une `error`, on coupe l'entraînement ; si c'est un `warning`, c'est juste à surveiller.
"""

from __future__ import annotations

import math
from collections.abc import Iterable, Mapping, Sequence
from dataclasses import dataclass
from datetime import datetime, timedelta
from statistics import quantiles

from intelligence.ranking import FEATURES_VERSION

FEATURE_KEYS = ("cosine", "cosine_reverse", "interests", "same_filiere", "views", "likes_received", "exposure", "popularity")


@dataclass(frozen=True)
class Issue:
    check: str
    severity: str  # "error" ou "warning"
    count: int
    detail: str = ""

    def as_dict(self) -> dict:
        return {"check": self.check, "severity": self.severity, "count": self.count, "detail": self.detail}


@dataclass(frozen=True)
class ImpressionCheckRow:
    id: int
    position: int
    policy: str
    propensity: float | None
    features: Mapping[str, object]
    shown_at: datetime
    decision: str
    decided_at: datetime | None


def check_duplicate_ids(event_ids: Iterable[object]) -> list[Issue]:
    seen: set[object] = set()
    dups = 0
    for e in event_ids:
        dups += e in seen
        seen.add(e)
    return [Issue("duplicate_event_ids", "error", dups, "l'unicité de event_id est violée")] if dups else []


def check_impressions(rows: Sequence[ImpressionCheckRow]) -> list[Issue]:
    bad_features = bad_version = bad_propensity = bad_time = bad_decision = missing_propensity = 0
    for r in rows:

        feats = r.features or {}
        if any(k not in feats or not _finite(feats[k]) for k in FEATURE_KEYS):
            bad_features += 1

        elif feats.get("v") != FEATURES_VERSION:
            bad_version += 1

        if r.propensity is not None and not 0.0 < r.propensity <= 1.0:
            bad_propensity += 1

        if r.policy == "explore" and r.propensity is None:
            missing_propensity += 1

        if r.decided_at is not None and r.decided_at < r.shown_at:
            bad_time += 1

        if r.decision not in ("", "like", "super_like", "dislike") or (r.decision and r.decided_at is None):
            bad_decision += 1
    issues = []

    for check, n, detail in (
        ("impression_features_invalid", bad_features, "mesures manquantes ou non finies : ligne inutilisable pour l'entraînement"),
        ("impression_features_version", bad_version, "version de mesures différente de celle du code"),
        ("impression_propensity_out_of_range", bad_propensity, "la probabilité d'affichage doit être dans ]0, 1]"),
        ("explore_without_propensity", missing_propensity, "une place tirée au hasard doit avoir sa probabilité"),
        ("decision_before_impression", bad_time, "décidé avant d'avoir été montré : horloges ou bug"),
        ("decision_inconsistent", bad_decision, "décision incohérente avec sa date"),
    ):
        if n:
            issues.append(Issue(check, "error", n, detail))
    return issues


def _finite(value: object) -> bool:
    if isinstance(value, bool):
        return True
    return isinstance(value, (int, float)) and math.isfinite(float(value))


def check_counter_drift(
    stored: Mapping[int, tuple[int, int]], truth: Mapping[int, tuple[int, int]], tolerance: float = 0.0
) -> tuple[list[Issue], dict[int, tuple[int, int]]]:
     """
     Compare les compteurs de `ProfileStats` (vues, likes) avec ce qu'on recompte depuis les logs,
     et renvoie les écarts ainsi que les vraies valeurs.
     Ces compteurs servent juste à accélérer l'affichage, donc s'il y a une différence,
     il faut juste considérer ce qu'il y a dans les logs.
     """

    fixes = {}

    for uid, real in truth.items():
        have = stored.get(uid, (0, 0))
        if have != real and any(abs(a - b) > tolerance * max(b, 1) for a, b in zip(have, real)):
            fixes[uid] = real
    issues = []

    if fixes:
        issues.append(Issue("counter_drift", "warning", len(fixes), "compteurs corrigés d'après le journal"))
    return issues, fixes


def check_event_lag(lags_seconds: Sequence[float], warn_after: float = 24 * 3600) -> list[Issue]:
    """Écart entre l'heure du téléphone et celle de réception.
      Un écart élevé est normal (hors ligne) mais
       s'il grandit, les durées et l'ordre des événements deviennent peu fiables."""

    if len(lags_seconds) < 20:
        return []

    p95 = quantiles(lags_seconds, n=20)[-1]
    if p95 > warn_after:

        return [Issue("event_lag_high", "warning", len(lags_seconds), f"95e centile de l'écart : {p95 / 3600:.1f} h")]
    return []


def check_freshness(last_event_at: datetime | None, now: datetime, max_age: timedelta = timedelta(hours=6)) -> list[Issue]:

    """
    Si on ne reçoit plus aucun event depuis un moment,
    soit l'app n'envoie plus rien, soit notre pipeline d'ingestion est tombé.
    """
    if last_event_at is None:
        return [Issue("no_events", "warning", 0, "aucun événement reçu")]

    if now - last_event_at > max_age:
        hours = (now - last_event_at).total_seconds() / 3600

        return [Issue("events_stale", "warning", 1, f"dernier événement il y a {hours:.1f} h")]
    return []


def check_label_balance(positives: int, total: int, low: float = 0.02, high: float = 0.98) -> list[Issue]:
    
    """
    Si le taux de like est proche de 0 % ou de 100 %,
    c'est sûrement un salo qui swipe bêtement en rafale ou un bug.
    """

    if total < 100:
        return []

    rate = positives / total
    if rate < low or rate > high:

        return [Issue("label_rate_extreme", "error", total, f"taux de like de {rate:.1%}")]
    return []


def run_checks(*groups: list[Issue]) -> list[Issue]:
    return sorted((i for g in groups for i in g), key=lambda i: (i.severity != "error", i.check))


def has_errors(issues: Sequence[Issue]) -> bool:
    return any(i.severity == "error" for i in issues)
