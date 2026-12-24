"""Échantillonnage pour l'audit humain des décisions automatiques."""
from __future__ import annotations

from collections.abc import Iterable
from typing import TypeVar

import numpy as np

T = TypeVar("T")


def reservoir_sample(stream: Iterable[T], k: int, rng: np.random.Generator) -> list[T]:
    """Tire uniformément k éléments d'un flux de longueur inconnue, en gardant seulement k éléments
    en mémoire.

    On peut ainsi faire relire des contenus acceptés et repérer ceux que le modèle a laissés passer,
    pas seulement ceux qu'il a signalés."""
    if k < 1:
        raise ValueError("k doit être >= 1")
    reservoir: list[T] = []
    for i, item in enumerate(stream, start=1):
        if i <= k:
            reservoir.append(item)
        else:
            j = int(rng.integers(1, i + 1))
            if j <= k:
                reservoir[j - 1] = item
    return reservoir
