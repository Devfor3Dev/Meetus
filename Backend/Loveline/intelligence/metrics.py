"""Métriques d'évaluation hors ligne et de suivi d'équité."""
from __future__ import annotations

import math
from collections.abc import Sequence


def recall_at_k(recommended: Sequence[int], relevant: set[int], k: int) -> float:
    if k < 1:
        raise ValueError("k doit être >= 1")
    if not relevant:
        return 0.0
    return len(set(recommended[:k]) & relevant) / len(relevant)


def ndcg_at_k(recommended: Sequence[int], relevant: set[int], k: int) -> float:
    if k < 1:
        raise ValueError("k doit être >= 1")
    dcg = sum(1.0 / math.log2(i + 2) for i, item in enumerate(recommended[:k]) if item in relevant)
    ideal = sum(1.0 / math.log2(i + 2) for i in range(min(len(relevant), k)))
    return dcg / ideal if ideal else 0.0


def gini(counts: Sequence[int]) -> float:
    """Mesure la concentration des impressions : 0 indique une répartition égale; une valeur proche de 1,
    que peu de profils en captent beaucoup.

    À suivre chaque semaine pour repérer une exposition trop concentrée.
    """
    if any(c < 0 for c in counts):
        raise ValueError("les compteurs doivent être >= 0")
    n, total = len(counts), sum(counts)
    if n == 0 or total == 0:
        return 0.0
    ordered = sorted(counts)
    weighted = sum((i + 1) * c for i, c in enumerate(ordered))
    return (2 * weighted) / (n * total) - (n + 1) / n
