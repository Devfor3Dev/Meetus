"""Diversification par pertinence marginale maximale (MMR)."""
from __future__ import annotations

from collections.abc import Sequence

import numpy as np


def mmr(scores: Sequence[float], vectors: np.ndarray, k: int, lam: float = 0.8) -> list[int]:
    """Choisit k indices en équilibrant score et diversité.

    À chaque sélection, on maximise `lam * score - (1 - lam) * similarité` avec les profils déjà retenus.
    Avec `lam=1`, l'ordre initial est conservé; plus `lam` baisse, plus les profils sont variés.
    Le coût est en O(k*n), pour un vivier de quelques centaines de profils.
    """
    if not 0.0 <= lam <= 1.0:
        raise ValueError("lam doit être dans [0, 1]")
    n = len(scores)
    if vectors.shape[0] != n:
        raise ValueError("un vecteur par score est attendu")
    k = min(k, n)
    if k <= 0:
        return []
    norms = np.linalg.norm(vectors, axis=1, keepdims=True)
    if np.any(norms == 0):
        raise ValueError("vecteur nul dans le vivier")
    unit = vectors / norms
    base = np.asarray(scores, dtype=np.float64)
    spread = float(base.max() - base.min())
    norm_scores = (base - base.min()) / spread if spread > 0 else np.ones(n)

    chosen = [int(np.argmax(norm_scores))]
    max_sim = unit @ unit[chosen[0]]
    while len(chosen) < k:
        value = lam * norm_scores - (1.0 - lam) * max_sim
        value[chosen] = -np.inf
        nxt = int(np.argmax(value))
        chosen.append(nxt)
        max_sim = np.maximum(max_sim, unit @ unit[nxt])
    return chosen
