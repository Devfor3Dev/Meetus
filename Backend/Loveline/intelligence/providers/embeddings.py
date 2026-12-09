"""Calcule des vecteurs de profil via un endpoint compatible avec l'API embeddings d'OpenAI.

Plusieurs fournisseurs et serveurs auto-hébergés reprennent ce format; vérifiez que l'endpoint
et le champ `model` sont pris en charge.
"""
from __future__ import annotations

import math
from typing import Any

import numpy as np

from .client import RemoteCaller
from .parsing import InvalidModelOutput


class OpenAICompatibleEmbedder:
    def __init__(self, caller: RemoteCaller, base_url: str, api_key: str, model: str, dim: int) -> None:
        if not (base_url.startswith("https://") and api_key and model and dim > 0):
            raise ValueError("base_url https, clé, modèle et dimension sont obligatoires")
        self._caller, self._url, self._model, self._dim = caller, base_url.rstrip("/") + "/embeddings", model, dim
        self._headers = {"authorization": f"Bearer {api_key}", "content-type": "application/json"}

    def embed(self, text: str) -> np.ndarray:
        if not text.strip():
            raise ValueError("texte vide : rien à encoder")
        response: dict[str, Any] = self._caller.post_json(self._url, self._headers, {"model": self._model, "input": [text]})
        try:
            vector = response["data"][0]["embedding"]
        except (KeyError, IndexError, TypeError) as exc:
            raise InvalidModelOutput("réponse d'embeddings inattendue") from exc
        if not isinstance(vector, list) or len(vector) != self._dim:
            raise InvalidModelOutput(f"dimension attendue {self._dim}")
        if not all(isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x) for x in vector):
            raise InvalidModelOutput("valeurs non numériques ou non finies")
        array = np.asarray(vector, dtype=np.float32)
        norm = float(np.linalg.norm(array))
        if norm < 1e-12:
            raise InvalidModelOutput("vecteur nul")
        return array / norm
