"""
Calcul des métriques produit (stockées chaque nuit dans `MetricSnapshot`).

Bon, ce qui se passe ici c'est qu'on surveille surtout l'équité d'exposition : si on classe les profils uniquement selon leur popularité,
les mêmes personnes prennent toute la visibilité pendant que les autres passent inaperçues et finissent par quitter l'app (déjà qu'on aura du mal à avoir des utilisateurs).
"""
from __future__ import annotations

from collections.abc import Mapping, Sequence
from datetime import datetime, timedelta

from intelligence.metrics import gini


def exposure_gini(views_by_profile: Mapping[int, int]) -> float:
   """
   0 = tout le monde a la même visibilité, proche de 1 = quelques profils raflent tout.
   """
   
   return gini(list(views_by_profile.values()))


def top_decile_share(views_by_profile: Mapping[int, int], popularity: Mapping[int, int]) -> float:
    """
    La part des affichages que prennent les 10 % de profils les plus likés.
    Si c'est bien réparti, on tourne autour de 10 %.
    """

    if not views_by_profile:
        return 0.0

    ranked = sorted(views_by_profile, key=lambda uid: (-popularity.get(uid, 0), uid))
    top = ranked[: max(1, len(ranked) // 10)]
    total = sum(views_by_profile.values())

    return sum(views_by_profile[u] for u in top) / total if total else 0.0


def starved_profiles(
    eligible_since: Mapping[int, datetime], first_shown: Mapping[int, datetime | None], now: datetime, grace: timedelta = timedelta(hours=48)
) -> list[int]:

    """Les profils actifs depuis plus de `grace` qui n'ont toujours eu aucun affichage : cela est dû au fait que le cold start n'a pas trop marché pour eux."""
    return sorted(uid for uid, since in eligible_since.items() if first_shown.get(uid) is None and now - since > grace)


def rate(part: int, whole: int) -> float:
    return part / whole if whole else 0.0


def decision_lag_median(lags_seconds: Sequence[float]) -> float:
    if not lags_seconds:
        return 0.0

    ordered = sorted(lags_seconds)
    mid = len(ordered) // 2

    return ordered[mid] if len(ordered) % 2 else (ordered[mid - 1] + ordered[mid]) / 2
