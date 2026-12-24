"""Filtre les profils éligibles et les classe pour le feed.

Les `Entry` sont déjà chargées; cette fonction n'a pas besoin de Django ni de la base de données.
"""
from __future__ import annotations

from collections.abc import Collection, Iterable
from dataclasses import dataclass

import numpy as np

from .eligibility import Profile, mutually_eligible
from .ranking import AffinityWeights, Person, Scored, rank


@dataclass(frozen=True)
class Entry:
    profile: Profile
    person: Person


def eligible_entries(viewer: Entry, pool: Iterable[Entry], excluded: Collection[int]) -> list[Entry]:
    """Garde les profils non exclus qui répondent chacun aux critères de l'autre."""
    excluded = set(excluded) | {viewer.profile.user_id}
    return [e for e in pool if e.profile.user_id not in excluded and mutually_eligible(viewer.profile, e.profile)]


def build_feed(
    viewer: Entry,
    pool: Iterable[Entry],
    *,
    seen: Collection[int],
    blocked: Collection[int],
    k: int,
    rng: np.random.Generator,
    weights: AffinityWeights = AffinityWeights(),
) -> list[Scored]:
    """`seen` contient les profils déjà montrés ou likés; `blocked` contient les blocages dans les deux sens."""
    eligible = [e.person for e in eligible_entries(viewer, pool, set(seen) | set(blocked))]
    return rank(viewer.person, eligible, k, rng, weights)
