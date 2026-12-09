"""Échantillonnage de Thompson pour équilibrer exploration et exploitation.

Il sert à ordonner les photos d'un profil et à faire une place aux profils encore peu vus.
"""
from __future__ import annotations

from collections.abc import Sequence
from dataclasses import dataclass

import numpy as np


@dataclass(frozen=True)
class Arm:
    successes: int
    trials: int

    def __post_init__(self) -> None:
        if self.trials < 0 or not 0 <= self.successes <= self.trials:
            raise ValueError("il faut 0 <= successes <= trials")


def sample(arm: Arm, rng: np.random.Generator, prior: tuple[float, float] = (1.0, 1.0)) -> float:
    """Tire une valeur dans la loi Beta a posteriori.

    Avec peu d'essais, les tirages varient davantage; la loi se resserre à mesure que les essais s'accumulent.
    """
    a0, b0 = prior
    if a0 <= 0 or b0 <= 0:
        raise ValueError("le prior doit être strictement positif")
    return float(rng.beta(a0 + arm.successes, b0 + arm.trials - arm.successes))


def order_by_thompson(
    arms: Sequence[Arm], rng: np.random.Generator, prior: tuple[float, float] = (1.0, 1.0)
) -> list[int]:
    """Indices des bras du meilleur au moins bon, selon un tirage de Thompson."""
    draws = [sample(arm, rng, prior) for arm in arms]
    return sorted(range(len(arms)), key=lambda i: -draws[i])
