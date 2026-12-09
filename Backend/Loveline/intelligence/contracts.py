from __future__ import annotations

from dataclasses import dataclass
from enum import IntEnum

from PIL import Image


class Verdict(IntEnum):
    """Verdicts classés du plus clément au plus sévère; le plus sévère l'emporte."""

    ACCEPT = 0
    REQUEST_CHANGE = 1  # L'utilisateur peut corriger le contenu (photo floue, numéro dans la bio).
    REVIEW = 2          # Un humain tranche; le modèle ne décide pas seul.
    REJECT = 3          # Réservé aux cas où le signal est très sûr.


@dataclass(frozen=True)
class Decision:
    verdict: Verdict
    reasons: tuple[str, ...]


@dataclass(frozen=True)
class ImageSubject:
    owner_id: int
    image: Image.Image


@dataclass(frozen=True)
class TextSubject:
    owner_id: int
    text: str
