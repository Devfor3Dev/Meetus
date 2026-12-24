"""Classe les profils selon la probabilité d'un match réciproque et leur exposition.

Le score multiplie les probabilités que chacun like l'autre par le facteur d'exposition. Si les
décisions sont indépendantes, le produit des deux probabilités donne la probabilité d'un match.
"""
from __future__ import annotations

import heapq
import math
from collections.abc import Sequence
from dataclasses import dataclass

import numpy as np

from .bandit import Arm, sample
from .rerank import mmr
from .vectors import cosine


def logistic(x: float) -> float:
    return 1.0 / (1.0 + math.exp(-x))


def wilson_lower_bound(successes: int, trials: int, z: float = 1.96) -> float:
    """Borne basse de l'intervalle de Wilson, qui tient compte du nombre de vues.

    Ainsi, 3 likes sur 3 vues ne pèsent pas autant que 60 sur 100.
    """
    if trials < 0 or not 0 <= successes <= trials:
        raise ValueError("il faut 0 <= successes <= trials")
    if trials == 0:
        return 0.0
    p = successes / trials
    denom = 1.0 + z * z / trials
    centre = p + z * z / (2 * trials)
    margin = z * math.sqrt((p * (1 - p) + z * z / (4 * trials)) / trials)
    return max(0.0, (centre - margin) / denom)


def exposure_multiplier(views: int, target_views: float, floor: float = 0.5, cap: float = 2.0) -> float:
    """Réduit le score des profils très souvent affichés et aide ceux qui le sont peu."""
    if views < 0 or target_views <= 0:
        raise ValueError("views >= 0 et target_views > 0 sont requis")
    return min(cap, max(floor, math.sqrt(target_views / (views + 1))))


@dataclass(frozen=True)
class AffinityWeights:
    """Poids de départ réglés à la main, à remplacer après quelques milliers de swipes avec les deux issues.

    Le modèle appris peut utiliser une régression logistique ou LightGBM.
    """

    bias: float = -1.0
    cosine: float = 2.0
    interests: float = 1.5
    filiere: float = 0.4


def jaccard(a: frozenset[str], b: frozenset[str]) -> float:
    union = a | b
    return len(a & b) / len(union) if union else 0.0


def affinity(cos_sim: float, shared_interests: float, same_filiere: bool, w: AffinityWeights) -> float:
    return logistic(w.bias + w.cosine * cos_sim + w.interests * shared_interests + w.filiere * float(same_filiere))


@dataclass(frozen=True)
class Person:
    user_id: int
    vector: np.ndarray  # qui je suis (bio + centres d'intérêt)
    taste: np.ndarray   # qui j'aime, appris des swipes
    interests: frozenset[str]
    filiere_id: int | None
    likes_received: int = 0
    views: int = 0
    boosted: bool = False


FEATURES_VERSION = 1


@dataclass(frozen=True)
class PairFeatures:
    """Mesures utilisées pour classer cette impression, conservées telles quelles pour l'entraînement.

    Les recalculer avec les vecteurs actuels introduirait le swipe à prédire dans les features
    (data leakage) et ne reproduirait plus le calcul effectué par le serveur.
    """

    cosine: float          # goût du spectateur · vecteur du candidat
    cosine_reverse: float  # goût du candidat · vecteur du spectateur
    interests: float       # Jaccard des centres d'intérêt
    same_filiere: bool
    views: int
    likes_received: int
    exposure: float        # facteur d'exposition appliqué
    popularity: float      # popularité utilisée (tirage de Thompson ou moyenne a posteriori)

    def as_dict(self) -> dict[str, float | int | bool]:
        return {
            "v": FEATURES_VERSION,
            "cosine": round(self.cosine, 6),
            "cosine_reverse": round(self.cosine_reverse, 6),
            "interests": round(self.interests, 6),
            "same_filiere": self.same_filiere,
            "views": self.views,
            "likes_received": self.likes_received,
            "exposure": round(self.exposure, 6),
            "popularity": round(self.popularity, 6),
        }


@dataclass(frozen=True)
class Scored:
    user_id: int
    score: float
    p_viewer_likes: float
    p_candidate_likes: float
    features: PairFeatures | None = None


def score_candidate(
    viewer: Person,
    cand: Person,
    w: AffinityWeights,
    rng: np.random.Generator,
    *,
    target_views: float = 50.0,
    cold_start_below: int = 30,
    popularity_weight: float = 0.3,
    prior: tuple[float, float] = (1.0, 4.0),
    boost_multiplier: float = 3.0,
) -> Scored:
    same_filiere = viewer.filiere_id is not None and viewer.filiere_id == cand.filiere_id
    common = jaccard(viewer.interests, cand.interests)
    cos_viewer = cosine(viewer.taste, cand.vector)
    cos_cand = cosine(cand.taste, viewer.vector)
    p_viewer = affinity(cos_viewer, common, same_filiere, w)
    p_cand = affinity(cos_cand, common, same_filiere, w)

    # Les likes antérieurs au journal d'impressions n'ont pas de vue enregistrée : on borne plutôt
    # que de faire échouer le fil entier pour un seul profil aux compteurs incohérents.
    views = max(cand.views, cand.likes_received)
    arm = Arm(cand.likes_received, views)
    if views < cold_start_below:
        popularity = sample(arm, rng, prior)  # exploration : un nouveau profil peut sortir du lot
    else:
        a0, b0 = prior
        popularity = (a0 + arm.successes) / (a0 + b0 + arm.trials)

    p_viewer = (p_viewer ** (1 - popularity_weight)) * (popularity ** popularity_weight)
    exposure = exposure_multiplier(views, target_views)
    score = p_viewer * p_cand * exposure * (boost_multiplier if cand.boosted else 1.0)
    features = PairFeatures(
        cosine=cos_viewer,
        cosine_reverse=cos_cand,
        interests=common,
        same_filiere=same_filiere,
        views=views,
        likes_received=cand.likes_received,
        exposure=exposure,
        popularity=popularity,
    )
    return Scored(cand.user_id, score, p_viewer, p_cand, features)


def rank(
    viewer: Person,
    candidates: Sequence[Person],
    k: int,
    rng: np.random.Generator,
    w: AffinityWeights = AffinityWeights(),
    *,
    mmr_lambda: float | None = 0.8,
    pool_factor: int = 5,
    boost_multiplier: float = 3.0,
) -> list[Scored]:
    """Renvoie les `k` profils à afficher.

    On garde d'abord les `pool_factor * k` meilleurs scores, puis on diversifie ce vivier avec MMR.
    """
    if k < 1:
        raise ValueError("k doit être >= 1")
    scored = [score_candidate(viewer, c, w, rng, boost_multiplier=boost_multiplier) for c in candidates]
    pool = heapq.nlargest(k * pool_factor, scored, key=lambda s: s.score)
    if mmr_lambda is None or len(pool) <= 1:
        return pool[:k]
    vectors = {c.user_id: c.vector for c in candidates}
    order = mmr([s.score for s in pool], np.stack([vectors[s.user_id] for s in pool]), k, mmr_lambda)
    return [pool[i] for i in order]
