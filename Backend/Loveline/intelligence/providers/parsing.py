"""Valide la réponse du modèle avant de l'utiliser.

Si le schéma ne correspond pas, le contenu part en revue plutôt que d'être accepté.
"""
from __future__ import annotations

import json
import math
from typing import Any

from .. import moderation as m


class InvalidModelOutput(ValueError):
    pass


MAX_FACES = 50


def extract_json_object(raw: str) -> dict[str, Any]:
    """Extrait le premier objet JSON; certains modèles entourent leur réponse de balises de code."""
    start = raw.find("{")
    if start == -1:
        raise InvalidModelOutput("aucun objet JSON")
    try:
        value, _ = json.JSONDecoder().raw_decode(raw[start:])
    except ValueError as exc:
        raise InvalidModelOutput("JSON invalide") from exc
    if not isinstance(value, dict):
        raise InvalidModelOutput("objet JSON attendu")
    return value


def _score(data: dict[str, Any], key: str) -> float:
    value = data.get(key)
    if isinstance(value, bool) or not isinstance(value, (int, float)):  # En Python, bool est un sous-type de int.
        raise InvalidModelOutput(f"{key} doit être un nombre")
    if not math.isfinite(value) or not 0.0 <= value <= 1.0:
        raise InvalidModelOutput(f"{key} hors de [0, 1]")
    return float(value)


def _flag(data: dict[str, Any], key: str) -> float:
    value = data.get(key)
    if not isinstance(value, bool):
        raise InvalidModelOutput(f"{key} doit être un booléen")
    return 1.0 if value else 0.0


def _count(data: dict[str, Any], key: str) -> float:
    value = data.get(key)
    if isinstance(value, bool) or not isinstance(value, int) or not 0 <= value <= MAX_FACES:
        raise InvalidModelOutput(f"{key} doit être un entier entre 0 et {MAX_FACES}")
    return float(value)


def parse_text_result(raw: str) -> dict[str, float]:
    data = extract_json_object(raw)
    return {
        m.TOXICITY: _score(data, "toxicity"),
        m.SCAM_HINT: _flag(data, "scam_or_solicitation"),
        m.CONTACT_INFO: _flag(data, "contact_info_shared"),
    }


def parse_image_result(raw: str) -> dict[str, float]:
    data = extract_json_object(raw)
    return {
        m.EXPLICIT: _score(data, "explicit"),
        m.FACE_COUNT: _count(data, "visible_faces"),
        m.NOT_A_PHOTO: _flag(data, "not_a_photo"),
        m.CONTACT_INFO: _flag(data, "contact_info_visible"),
    }
