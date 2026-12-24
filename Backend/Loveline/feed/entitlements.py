"""Droits d'usage de Retour, Super like et Boost selon l'abonnement.

Les quotas par défaut sont des PROPOSITIONS à valider avec le produit : ils sont dans `settings.FEED_ENTITLEMENTS`,
pas dans le code. `None` veut dire illimité, `0` veut dire réservé aux autres abonnements."""
from __future__ import annotations

from collections.abc import Mapping
from dataclasses import dataclass

DEFAULT_PLAN = "medium"

DEFAULT_TABLE: dict[str, dict[str, int | None]] = {
    "medium": {"rewinds_per_day": 0, "super_likes_per_day": 1, "boosts_per_month": 0},
    "premium": {"rewinds_per_day": None, "super_likes_per_day": 5, "boosts_per_month": 1},
    "gold": {"rewinds_per_day": None, "super_likes_per_day": 10, "boosts_per_month": 3},
}


@dataclass(frozen=True)
class Limits:
    rewinds_per_day: int | None
    super_likes_per_day: int | None
    boosts_per_month: int | None


def limits_for(plan: str, table: Mapping[str, Mapping[str, int | None]] | None = None) -> Limits:
    """Limites d'un abonnement. Un abonnement inconnu est traité comme le gratuit"""
    table = table or DEFAULT_TABLE
    row = table.get(plan) or table.get(DEFAULT_PLAN) or DEFAULT_TABLE[DEFAULT_PLAN]
    return Limits(row.get("rewinds_per_day"), row.get("super_likes_per_day"), row.get("boosts_per_month"))


def remaining(limit: int | None, used: int) -> int | None:
    """Combien il en reste. None = illimité. même si le quota a été réduit après coup."""
    if limit is None:
        return None
    return max(limit - used, 0)


def allowed(limit: int | None, used: int) -> bool:
    return limit is None or used < limit


def denial_message(feature: str, limit: int | None) -> str:
    """Message à montrer quand une action est refusée : on distingue « pas pour ton abonnement » de « quota du jour épuisé »."""
    names = {"rewind": "Le retour", "super_like": "Le super like", "boost": "Le boost"}
    name = names.get(feature, "Cette fonction")
    if limit == 0:
        return f"{name} est réservé aux abonnés."
    if feature == "boost":
        return "Tu as utilisé tous tes boosts de ce mois."
    if feature == "super_like":
        return "Tu as utilisé tous tes super likes du jour."
    return "Tu as atteint ta limite du jour."
