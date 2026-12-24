"""Éligibilité mutuelle : qui peut apparaître dans le swipe de qui, avant tout calcul de score."""
from __future__ import annotations

from dataclasses import dataclass
from datetime import date


@dataclass(frozen=True)
class Preferences:
    interested_in: frozenset[str]
    min_age: int = 18
    max_age: int = 99

    def __post_init__(self) -> None:
        if self.min_age > self.max_age:
            raise ValueError("min_age doit être <= max_age")


@dataclass(frozen=True)
class Profile:
    user_id: int
    gender: str
    age: int
    preferences: Preferences


def age_on(birth: date, today: date) -> int:
    years = today.year - birth.year
    return years - ((today.month, today.day) < (birth.month, birth.day))


def wants(a: Profile, b: Profile) -> bool:
    prefs = a.preferences
    return b.gender in prefs.interested_in and prefs.min_age <= b.age <= prefs.max_age


def mutually_eligible(a: Profile, b: Profile) -> bool:
    """Les deux profils doivent répondre aux critères de l'autre; personne ne peut être son propre candidat."""
    return a.user_id != b.user_id and wants(a, b) and wants(b, a)
