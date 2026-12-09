"""Lectures de l'app intelligence : poids actifs, vecteurs de profil et de goût."""
from __future__ import annotations

import time

import numpy as np

from . import vectors
from .ranking import AffinityWeights

HAND_TUNED = "hand-v1"
_CACHE_SECONDS = 60
_cache: dict[str, tuple[float, tuple[AffinityWeights, str]]] = {}


def active_affinity_weights() -> tuple[AffinityWeights, str]:
    """Renvoie les poids actifs, ou ceux réglés à la main si aucun modèle n'est promu.

    Le résultat reste en cache une minute.
    """
    now = time.monotonic()
    hit = _cache.get("affinity")
    if hit and now - hit[0] < _CACHE_SECONDS:
        return hit[1]

    from .models import ModelVersion

    active = ModelVersion.objects.filter(name="affinity", status=ModelVersion.Status.ACTIVE).first()
    if active is None:
        value = (AffinityWeights(), HAND_TUNED)
    else:
        value = (AffinityWeights(**active.weights), active.version)
    _cache["affinity"] = (now, value)
    return value


def clear_cache() -> None:
    _cache.clear()


def vector_for(stored: bytes | None, stored_dim: int | None, tokens: list[str], user_id: int, dim: int) -> np.ndarray:
    """Renvoie le vecteur du profil s'il a la bonne dimension, sinon un vecteur de repli basé sur les intérêts.

    `cosine` refuse les vecteurs nuls. Si le profil n'a aucun jeton, l'identifiant du compte en fournit un stable.
    """
    if stored is not None and stored_dim == dim:
        return vectors.from_bytes(bytes(stored), stored_dim)
    return vectors.hashed_vector(tokens or [f"uid:{user_id}"], dim)
