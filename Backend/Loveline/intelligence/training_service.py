"""Entraîne le modèle d'affinité depuis le journal et décide s'il remplace le modèle actif."""
from __future__ import annotations

from dataclasses import dataclass

from analytics import datasets

from . import selectors, training
from .ranking import AffinityWeights

UNBIASED_MIN = 200  # Nombre minimal d'impressions exploratoires pour évaluer le modèle.


@dataclass(frozen=True)
class Outcome:
    weights: AffinityWeights
    challenger: training.Evaluation
    champion: training.Evaluation
    promote: bool
    reason: str
    n_train: int
    n_valid: int
    validated_on: str  # "explore" (impressions non biaisées) ou "all".


def decide(rows: list[datasets.TrainingRow], current: AffinityWeights, validation_fraction: float = 0.2) -> Outcome:
    """Entraîne sur les anciens swipes et valide sur les plus récents, avec les mêmes swipes pour les deux modèles.

    S'il y a assez d'impressions tirées au hasard, l'évaluation porte sur celles-ci, qui ne dépendent pas du
    classement actuel. Sinon, toutes les impressions de validation sont utilisées.
    """
    train, valid = datasets.time_split(rows, validation_fraction)
    weights = training.fit_affinity(datasets.to_swipe_rows(train))  # ValueError si moins de 200 swipes ou une seule issue.
    explore = datasets.unbiased(valid)
    on_explore = len(explore) >= UNBIASED_MIN
    valid_rows = datasets.to_swipe_rows(explore if on_explore else valid)
    challenger = training.evaluate(valid_rows, weights)
    champion = training.evaluate(valid_rows, current)
    promote, reason = training.should_promote(champion, challenger)
    return Outcome(weights, challenger, champion, promote, reason, len(train), len(valid_rows), "explore" if on_explore else "all")


def train_affinity_model(now=None) -> dict:
    from django.db import transaction
    from django.utils import timezone

    from .models import ModelVersion

    now = now or timezone.now()
    rows, dropped = datasets.clean(datasets_rows())
    frame = datasets.to_frame(rows)
    info = datasets.manifest(frame, dropped=dropped)
    current, current_version = selectors.active_affinity_weights()
    try:
        outcome = decide(rows, current)
    except ValueError as exc:
        return {"skipped": str(exc), "rows": info["rows"]}

    status = ModelVersion.Status.ACTIVE if outcome.promote else ModelVersion.Status.REJECTED
    with transaction.atomic():
        if outcome.promote:
            ModelVersion.objects.filter(name="affinity", status=ModelVersion.Status.ACTIVE).update(status=ModelVersion.Status.RETIRED)
        ModelVersion.objects.create(
            name="affinity", version=now.strftime("%Y%m%d-%H%M%S"), status=status,
            weights={"bias": outcome.weights.bias, "cosine": outcome.weights.cosine, "interests": outcome.weights.interests, "filiere": outcome.weights.filiere},
            metrics={"challenger": outcome.challenger.as_dict(), "champion": outcome.champion.as_dict(), "validated_on": outcome.validated_on, "replaced": current_version},
            dataset_sha256=info["sha256"], n_train=outcome.n_train, n_valid=outcome.n_valid, note=outcome.reason[:200],
            activated_at=now if outcome.promote else None,
        )
    selectors.clear_cache()
    return {"promoted": outcome.promote, "reason": outcome.reason, "auc": round(outcome.challenger.auc, 4), "validated_on": outcome.validated_on, "rows": info["rows"]}


def datasets_rows():
    from analytics import selectors as data_selectors

    return data_selectors.training_rows()
