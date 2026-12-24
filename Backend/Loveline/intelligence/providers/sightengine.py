"""Modère les images avec les modèles Sightengine `nudity-2.1` et `face-analysis`.

La requête suit la documentation publique consultée le 21 novembre 2026 (« API Reference »,
« Nudity Detection » et « Face Analysis ») : POST multipart vers `/1.0/check.json` avec
`api_user`, `api_secret`, `models` et le fichier `media`.

Le liveness, la détection d'images générées par IA, l'OCR et la modération de texte ne sont pas
implémentés ici. Vérifiez les identifiants et les tarifs dans le tableau de bord du compte.
"""
from __future__ import annotations

import math
from collections.abc import Mapping
from typing import Any

from PIL import Image

from .. import moderation as m
from ..media_io import prepare_for_remote
from ..contracts import ImageSubject
from .client import RemoteCaller
from .parsing import InvalidModelOutput

API_URL = "https://api.sightengine.com/1.0/check.json"
MODELS = "nudity-2.1,face-analysis"
MIN_SIDE = 8  # La documentation exige au moins 8 pixels sur un côté.
EXPLICIT_CLASSES = ("sexual_activity", "sexual_display", "erotica")  # Classes de contenu explicite.
HEAVY_OBSTRUCTION = ("heavy", "extreme", "complete")


def _unit(value: Any, where: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value) or not 0.0 <= value <= 1.0:
        raise InvalidModelOutput(f"{where} doit être un nombre dans [0, 1]")
    return float(value)


def _mapping(value: Any, where: str) -> Mapping[str, Any]:
    if not isinstance(value, dict):
        raise InvalidModelOutput(f"{where} doit être un objet")
    return value


def parse_response(response: Mapping[str, Any]) -> dict[str, float]:
    """Convertit la réponse en signaux; une donnée manquante ou mal formée envoie le contenu en revue."""
    if response.get("status") != "success":
        raise InvalidModelOutput("la requête n'a pas réussi")
    nudity = _mapping(response.get("nudity"), "nudity")
    explicit = max(_unit(nudity.get(key), f"nudity.{key}") for key in EXPLICIT_CLASSES)

    faces, artificial = response.get("faces"), response.get("artificial_faces")
    if not isinstance(faces, list) or not isinstance(artificial, list):
        raise InvalidModelOutput("faces et artificial_faces doivent être des listes")

    obstruction = quality_low = 0.0
    for face in faces:
        attributes = _mapping(_mapping(face, "face").get("attributes"), "face.attributes")
        heavy = _mapping(attributes.get("obstruction"), "obstruction")
        obstruction = max(obstruction, min(1.0, sum(_unit(heavy.get(k), f"obstruction.{k}") for k in HEAVY_OBSTRUCTION)))
        quality_low = max(quality_low, _unit(_mapping(attributes.get("quality"), "quality").get("low"), "quality.low"))

    return {
        m.EXPLICIT: explicit,
        m.FACE_COUNT: float(len(faces)),
        # Sans visage réel, un visage artificiel (dessin, masque ou rendu 3D) indique que l'image n'est pas une photo.
        m.NOT_A_PHOTO: 1.0 if (not faces and artificial) else 0.0,
        m.FACE_OBSTRUCTION: obstruction,
        m.FACE_LOW_QUALITY: quality_low,
    }


class SightengineImageModerator:
    name = "sightengine_image"
    provides = frozenset({m.EXPLICIT, m.FACE_COUNT, m.NOT_A_PHOTO, m.FACE_OBSTRUCTION, m.FACE_LOW_QUALITY})

    def __init__(self, caller: RemoteCaller, api_user: str, api_secret: str) -> None:
        if not api_user or not api_secret:
            raise ValueError("api_user et api_secret sont obligatoires")
        self._caller = caller
        self._credentials = {"api_user": api_user, "api_secret": api_secret}

    def analyze(self, subject: ImageSubject) -> Mapping[str, float]:
        image: Image.Image = subject.image
        if max(image.size) < MIN_SIDE:
            raise ValueError("image trop petite pour le fournisseur")
        # Les identifiants restent dans le corps du formulaire, pas dans l'URL enregistrée dans les logs.
        response = self._caller.post_multipart(
            API_URL,
            headers={},
            fields={**self._credentials, "models": MODELS},
            files={"media": ("photo.jpg", prepare_for_remote(image), "image/jpeg")},
        )
        return parse_response(response)
