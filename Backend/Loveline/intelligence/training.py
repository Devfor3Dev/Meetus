"""Entraîne les poids d'affinité à partir des swipes enregistrés.

Chaque ligne reprend les features calculées au moment du swipe et son issue (like ou pass). La
régression logistique produit directement les poids attendus par `AffinityWeights`.

Un modèle collaboratif pré-entraîné sur un jeu public peut aussi fournir les vecteurs utilisés
par `Person.vector` et `Person.taste` (voir `docs/ml/03`).
"""
from __future__ import annotations

from collections.abc import Sequence
from dataclasses import dataclass

import numpy as np

from .ranking import AffinityWeights

MIN_ROWS = 200  # En dessous, les poids sont trop sensibles aux données.


@dataclass(frozen=True)
class SwipeRow:
    cosine: float
    interests: float
    same_filiere: bool
    liked: bool


def _matrix(rows: Sequence[SwipeRow]) -> tuple[np.ndarray, np.ndarray]:
    x = np.array([[r.cosine, r.interests, float(r.same_filiere)] for r in rows], dtype=np.float64)
    y = np.array([r.liked for r in rows], dtype=np.int64)
    return x, y


def fit_affinity(rows: Sequence[SwipeRow], regularization: float = 1.0) -> AffinityWeights:
    """Ajuste les poids; il faut assez de swipes et au moins un like et un pass."""
    if len(rows) < MIN_ROWS:
        raise ValueError(f"au moins {MIN_ROWS} swipes sont nécessaires, reçu {len(rows)}")
    x, y = _matrix(rows)
    if y.min() == y.max():
        raise ValueError("le jeu ne contient qu'une seule issue : rien à apprendre")
    if regularization <= 0:
        raise ValueError("regularization doit être > 0")
    from sklearn.linear_model import LogisticRegression

    model = LogisticRegression(C=regularization, max_iter=1000).fit(x, y)
    cosine, interests, filiere = (float(c) for c in model.coef_[0])
    return AffinityWeights(bias=float(model.intercept_[0]), cosine=cosine, interests=interests, filiere=filiere)


def predict(rows: Sequence[SwipeRow], w: AffinityWeights) -> np.ndarray:
    x, _ = _matrix(rows)
    z = w.bias + x @ np.array([w.cosine, w.interests, w.filiere])
    return 1.0 / (1.0 + np.exp(-z))


def auc(rows: Sequence[SwipeRow], w: AffinityWeights) -> float:
    """Calcule l'AUC sur des swipes que le modèle n'a pas vus, par exemple un jeu de validation."""
    _, y = _matrix(rows)
    if y.min() == y.max():
        raise ValueError("l'AUC exige les deux issues")
    from sklearn.metrics import roc_auc_score

    return float(roc_auc_score(y, predict(rows, w)))


def split_by_time(rows: Sequence[SwipeRow], validation_fraction: float = 0.2) -> tuple[list[SwipeRow], list[SwipeRow]]:
    """Découpe les lignes par date, de la plus ancienne à la plus récente.

    Une découpe aléatoire laisserait fuiter le futur dans l'entraînement et gonflerait les scores.
    """
    if not 0.0 < validation_fraction < 1.0:
        raise ValueError("validation_fraction doit être dans ]0, 1[")
    cut = int(len(rows) * (1.0 - validation_fraction))
    return list(rows[:cut]), list(rows[cut:])


@dataclass(frozen=True)
class Evaluation:
    """Résultats du modèle sur des swipes qu'il n'a pas vus."""

    auc: float
    log_loss: float
    n: int
    positive_rate: float

    def as_dict(self) -> dict[str, float | int]:
        return {"auc": round(self.auc, 5), "log_loss": round(self.log_loss, 5), "n": self.n,
                "positive_rate": round(self.positive_rate, 5)}


def evaluate(rows: Sequence[SwipeRow], w: AffinityWeights) -> Evaluation:
    """L'AUC mesure si les likes sont classés avant les passes.
    La log loss mesure la qualité des probabilités du classement."""
    from sklearn.metrics import log_loss

    _, y = _matrix(rows)
    if y.min() == y.max():
        raise ValueError("l'évaluation exige les deux issues")
    p = np.clip(predict(rows, w), 1e-6, 1 - 1e-6)
    return Evaluation(auc=auc(rows, w), log_loss=float(log_loss(y, p)), n=len(rows), positive_rate=float(y.mean()))


def should_promote(
    champion: Evaluation | None,
    challenger: Evaluation,
    *,
    min_valid_rows: int = 200,
    min_auc: float = 0.55,
    min_gain: float = 0.005,
    max_log_loss_increase: float = 0.002,
) -> tuple[bool, str]:
    """Décide si le candidat remplace le modèle actif.

    Il faut assez de swipes de validation, un résultat meilleur que le hasard et un gain d'AUC
    suffisant, sans hausse notable de la log loss. Renvoie aussi le motif de la décision.
    """
    if challenger.n < min_valid_rows:
        return False, f"validation trop petite ({challenger.n} < {min_valid_rows})"
    if challenger.auc < min_auc:
        return False, f"AUC {challenger.auc:.3f} trop proche du hasard (minimum {min_auc})"
    if champion is None:
        return True, "aucun modèle appris en place"
    if challenger.log_loss > champion.log_loss + max_log_loss_increase:
        return False, f"perte logarithmique en hausse ({challenger.log_loss:.4f} > {champion.log_loss:.4f})"
    if challenger.auc < champion.auc + min_gain:
        return False, f"gain d'AUC insuffisant ({challenger.auc - champion.auc:+.4f} < {min_gain})"
    return True, f"AUC {champion.auc:.3f} -> {challenger.auc:.3f}"
