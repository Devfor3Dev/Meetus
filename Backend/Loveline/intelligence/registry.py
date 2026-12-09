"""Construit les analyseurs distants selon les réglages de Loveline.

Quand `LOVELINE_ML_ENABLED` est désactivé (par défaut en test et en CI), aucun appel n'est envoyé.
Les signaux attendus restent requis : sans fournisseur, le contenu part en revue.
"""
from __future__ import annotations

from functools import lru_cache

from django.conf import settings

from .providers.client import RemoteCaller


@lru_cache(maxsize=1)
def caller() -> RemoteCaller:
    # Partage le même coupe-circuit dans tout le processus.
    return RemoteCaller()


def _enabled() -> bool:
    return bool(getattr(settings, "LOVELINE_ML_ENABLED", False))


def remote_image_analyzers() -> list:
    if not _enabled():
        return []
    cfg = settings.LOVELINE_ML
    provider = cfg.get("IMAGE_PROVIDER", "sightengine")
    if provider == "sightengine":
        from .providers.sightengine import SightengineImageModerator

        return [SightengineImageModerator(caller(), cfg["SIGHTENGINE_USER"], cfg["SIGHTENGINE_SECRET"])]
    if provider == "anthropic":
        from .providers.anthropic import AnthropicImageModerator

        return [AnthropicImageModerator(caller(), cfg["API_KEY"], cfg["MODERATION_MODEL"])]
    raise ValueError(f"IMAGE_PROVIDER inconnu : {provider}")


def remote_text_analyzers() -> list:
    if not _enabled():
        return []
    from .providers.anthropic import AnthropicTextModerator

    cfg = settings.LOVELINE_ML
    return [AnthropicTextModerator(caller(), cfg["API_KEY"], cfg["MODERATION_MODEL"])]
