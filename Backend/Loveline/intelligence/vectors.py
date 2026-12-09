"""Vecteurs de profil et de goût, avec recherche exacte des profils proches.

À l'échelle d'un campus, l'index exact donne les résultats sans réglage et en quelques millisecondes.
HNSW (pgvector) ne devient utile qu'au-delà de plusieurs dizaines de milliers de profils.
"""
from __future__ import annotations

import hashlib
from collections.abc import Iterable, Sequence

import numpy as np

EPS = 1e-12


def unit(vector: np.ndarray) -> np.ndarray:
    v = np.asarray(vector, dtype=np.float32)
    norm = float(np.linalg.norm(v))
    if norm < EPS:
        raise ValueError("vecteur nul : impossible à normaliser")
    return v / norm


def cosine(a: np.ndarray, b: np.ndarray) -> float:
    return float(np.dot(unit(a), unit(b)))


def taste_vector(
    own: np.ndarray,
    liked: Sequence[np.ndarray] = (),
    passed: Sequence[np.ndarray] = (),
    *,
    alpha: float = 1.0,
    beta: float = 0.8,
    gamma: float = 0.2,
) -> np.ndarray:
    """Ajuste le vecteur de profil avec la formule de Rocchio.

    Les likes rapprochent des profils concernés et les passes en éloignent. Un pass pèse moins
    qu'un like (`gamma < beta`), car il peut être donné par distraction.
    """
    query = alpha * unit(own)
    if liked:
        query = query + beta * np.mean([unit(v) for v in liked], axis=0)
    if passed:
        query = query - gamma * np.mean([unit(v) for v in passed], axis=0)
    norm = float(np.linalg.norm(query))
    return unit(own) if norm < EPS else (query / norm).astype(np.float32)


class ExactIndex:
    """Index exact de vecteurs unitaires.

    `argpartition` isole les k meilleurs en O(n); on trie ensuite uniquement ceux-là.
    """

    def __init__(self, ids: Sequence[int], vectors: np.ndarray) -> None:
        matrix = np.asarray(vectors, dtype=np.float32)
        if matrix.ndim != 2 or matrix.shape[0] != len(ids):
            raise ValueError("une ligne de vecteurs est attendue par identifiant")
        norms = np.linalg.norm(matrix, axis=1, keepdims=True)
        if np.any(norms < EPS):
            raise ValueError("l'index contient un vecteur nul")
        self._ids = np.asarray(ids)
        self._matrix = matrix / norms

    def __len__(self) -> int:
        return len(self._ids)

    def search(
        self, query: np.ndarray, k: int, exclude: frozenset[int] = frozenset()
    ) -> list[tuple[int, float]]:
        if k < 1:
            raise ValueError("k doit être >= 1")
        if not len(self._ids):
            return []
        sims = self._matrix @ unit(query)
        if exclude:
            sims = np.where(np.isin(self._ids, list(exclude)), -np.inf, sims)
        available = int(np.isfinite(sims).sum())
        k = min(k, available)
        if k == 0:
            return []
        top = np.argpartition(-sims, k - 1)[:k]
        top = top[np.argsort(-sims[top])]
        return [(int(self._ids[i]), float(sims[i])) for i in top]


def to_bytes(vector: np.ndarray) -> bytes:
    return np.asarray(vector, dtype="<f4").tobytes()


def from_bytes(data: bytes, dim: int) -> np.ndarray:
    array = np.frombuffer(data, dtype="<f4")
    if array.shape[0] != dim:
        raise ValueError(f"dimension attendue {dim}, reçue {array.shape[0]}")
    return array.copy()


def hashed_vector(tokens: Iterable[str], dim: int) -> np.ndarray:
    """Construit un vecteur de repli quand le profil n'a pas encore de vecteur calculé.

    Chaque jeton est projeté sur une dimension par un hash stable, avec un signe qui permet aux
    collisions de se compenser. Les profils ayant des intérêts communs restent ainsi proches.
    Une liste vide donne un vecteur nul; l'appelant doit fournir au moins un jeton avant `cosine`
    (voir `selectors.vector_for`).
    """
    if dim < 1:
        raise ValueError("dim doit être >= 1")
    vector = np.zeros(dim, dtype=np.float32)
    for token in tokens:
        digest = hashlib.blake2b(token.encode("utf-8"), digest_size=8).digest()
        index = int.from_bytes(digest[:4], "little") % dim
        vector[index] += 1.0 if digest[4] & 1 else -1.0
    norm = float(np.linalg.norm(vector))
    return vector / norm if norm > 0 else vector
