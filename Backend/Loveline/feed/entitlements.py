"""Règles de quotas liées au plan d'abonnement."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Mapping


@dataclass(frozen=True)
class Limits:
    rewinds_per_day: int | None
    super_likes_per_day: int | None
    boosts_per_month: int | None


def limits_for(plan: str, configured: Mapping[str, Mapping[str, int | None]]) -> Limits:
    values = configured.get(plan, configured["medium"])
    return Limits(
        rewinds_per_day=values["rewinds_per_day"],
        super_likes_per_day=values["super_likes_per_day"],
        boosts_per_month=values["boosts_per_month"],
    )


def allowed(limit: int | None, used: int) -> bool:
    return limit is None or used < limit


def remaining(limit: int | None, used: int) -> int | None:
    return None if limit is None else max(limit - used, 0)


def denial_message(action: str, limit: int | None) -> str:
    labels = {
        "super_like": "super likes",
        "rewind": "retours",
        "boost": "boosts",
    }
    label = labels.get(action, action)
    if limit is None:
        return f"L'action {label} n'est pas disponible pour le moment."
    return f"Votre quota de {label} est atteint. Passez à un abonnement supérieur pour continuer."