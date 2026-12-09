"""Règles qui transforment les signaux des analyseurs en verdict de modération.

Le rejet automatique est réservé aux cas explicites très sûrs. Les autres contenus demandent
une correction ou une revue humaine. Les seuils restent à calibrer sur des contenus étiquetés du campus.
"""
from __future__ import annotations

import math
from collections.abc import Collection, Mapping
from dataclasses import dataclass

from .contracts import Decision, Verdict

EXPLICIT = "explicit_content"
FACE_COUNT = "face_count"
SHARPNESS = "sharpness"
BRIGHTNESS = "brightness"
DUPLICATE_DISTANCE = "duplicate_distance"  # 64 si aucun autre compte ne correspond.
FACE_MATCH = "face_match"
TOXICITY = "toxicity"
CONTACT_INFO = "contact_info"
SCAM_HINT = "scam_hint"
FACE_OBSTRUCTION = "face_obstruction"    # visage fortement masqué (masque, objet), 0 à 1
FACE_LOW_QUALITY = "face_low_quality"    # visage à peine reconnaissable, 0 à 1
NOT_A_PHOTO = "not_a_photo"  # capture d'écran, mème, dessin


@dataclass(frozen=True)
class Policy:
    explicit_reject: float = 0.90
    explicit_review: float = 0.50
    toxicity_reject: float = 0.92
    toxicity_review: float = 0.60
    min_sharpness: float = 40.0
    min_brightness: float = 35.0
    max_brightness: float = 225.0
    duplicate_max_hamming: int = 6
    max_face_obstruction: float = 0.5
    max_face_low_quality: float = 0.5
    min_face_match: float = 0.363  # Seuil à ajuster selon le fournisseur de vérification par selfie.

    def __post_init__(self) -> None:
        if not 0.0 <= self.explicit_review <= self.explicit_reject <= 1.0:
            raise ValueError("explicit_review doit être <= explicit_reject, dans [0, 1]")
        if not 0.0 <= self.toxicity_review <= self.toxicity_reject <= 1.0:
            raise ValueError("toxicity_review doit être <= toxicity_reject, dans [0, 1]")
        if self.min_brightness >= self.max_brightness:
            raise ValueError("min_brightness doit être < max_brightness")


DEFAULT_POLICY = Policy()


def decide(
    signals: Mapping[str, float],
    policy: Policy = DEFAULT_POLICY,
    *,
    expected: Collection[str] = (),
    require_face: bool = False,
) -> Decision:
    """Décide à partir des signaux d'une photo ou d'une bio.

    `expected` contient les signaux attendus. S'il en manque un ou qu'il vaut NaN, le contenu
    part en revue plutôt que d'être accepté par défaut.
    """
    found: list[tuple[Verdict, str]] = []

    for name in sorted(set(expected)):
        value = signals.get(name)
        if value is None:
            found.append((Verdict.REVIEW, f"analyzer_missing:{name}"))
        elif math.isnan(value):
            found.append((Verdict.REVIEW, f"invalid_signal:{name}"))

    def get(name: str) -> float | None:
        value = signals.get(name)
        return None if value is None or math.isnan(value) else value

    if (v := get(EXPLICIT)) is not None:
        if v >= policy.explicit_reject:
            found.append((Verdict.REJECT, "explicit_content"))
        elif v >= policy.explicit_review:
            found.append((Verdict.REVIEW, "explicit_content_uncertain"))

    if (v := get(TOXICITY)) is not None:
        if v >= policy.toxicity_reject:
            found.append((Verdict.REJECT, "toxic_text"))
        elif v >= policy.toxicity_review:
            found.append((Verdict.REVIEW, "toxic_text_uncertain"))

    if require_face and (v := get(FACE_COUNT)) is not None:
        if v < 1:
            found.append((Verdict.REQUEST_CHANGE, "no_face"))
        elif v > 1:
            found.append((Verdict.REQUEST_CHANGE, "several_faces"))

    if (v := get(SHARPNESS)) is not None and v < policy.min_sharpness:
        found.append((Verdict.REQUEST_CHANGE, "blurry"))

    if (v := get(BRIGHTNESS)) is not None:
        if v < policy.min_brightness:
            found.append((Verdict.REQUEST_CHANGE, "too_dark"))
        elif v > policy.max_brightness:
            found.append((Verdict.REQUEST_CHANGE, "too_bright"))

    # Une empreinte déjà associée à un autre compte entraîne une revue.
    if (v := get(DUPLICATE_DISTANCE)) is not None and v <= policy.duplicate_max_hamming:
        found.append((Verdict.REVIEW, "photo_used_by_other_account"))

    if (v := get(FACE_MATCH)) is not None and v < policy.min_face_match:
        found.append((Verdict.REVIEW, "selfie_does_not_match"))

    if (v := get(FACE_OBSTRUCTION)) is not None and v >= policy.max_face_obstruction:
        found.append((Verdict.REQUEST_CHANGE, "face_obscured"))

    if (v := get(FACE_LOW_QUALITY)) is not None and v >= policy.max_face_low_quality:
        found.append((Verdict.REQUEST_CHANGE, "face_low_quality"))

    if (v := get(NOT_A_PHOTO)) is not None and v >= 1:
        found.append((Verdict.REQUEST_CHANGE, "not_a_photo"))

    if (v := get(CONTACT_INFO)) is not None and v >= 1:
        found.append((Verdict.REQUEST_CHANGE, "contact_info_in_text"))

    if (v := get(SCAM_HINT)) is not None and v >= 1:
        found.append((Verdict.REVIEW, "scam_hint_in_text"))

    if not found:
        return Decision(Verdict.ACCEPT, ())
    found.sort(key=lambda item: (-item[0], item[1]))
    return Decision(found[0][0], tuple(reason for _, reason in found))
