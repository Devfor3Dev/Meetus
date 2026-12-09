"""Contrôles locaux de qualité d'image et de doublons; l'évaluation du contenu est confiée aux fournisseurs distants."""
from __future__ import annotations

from collections.abc import Mapping

from . import moderation as m
from . import quality
from .phash import HashIndex, dhash_with_mirror
from .contracts import ImageSubject


class QualityAnalyzer:
    name = "quality"
    provides = frozenset({m.SHARPNESS, m.BRIGHTNESS})

    def analyze(self, subject: ImageSubject) -> Mapping[str, float]:
        gray = quality.to_gray(subject.image)
        return {m.SHARPNESS: quality.sharpness(gray), m.BRIGHTNESS: quality.brightness(gray)}


class DuplicateAnalyzer:
    name = "duplicate"
    provides = frozenset({m.DUPLICATE_DISTANCE})

    def __init__(self, index: HashIndex) -> None:
        self._index = index

    def analyze(self, subject: ImageSubject) -> Mapping[str, float]:
        direct, mirrored = dhash_with_mirror(subject.image)
        d1, _ = self._index.nearest_other_owner(direct, subject.owner_id)
        d2, _ = self._index.nearest_other_owner(mirrored, subject.owner_id)
        return {m.DUPLICATE_DISTANCE: float(min(d1, d2))}
