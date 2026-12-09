"""Charge une image téléversée après avoir vérifié son format, sa taille et ses dimensions."""
from __future__ import annotations

import io

from PIL import Image, ImageOps, UnidentifiedImageError

MAX_BYTES = 10 * 1024 * 1024
MAX_PIXELS = 40_000_000  # Au-delà, le décodage peut consommer trop de mémoire.
ALLOWED_FORMATS = frozenset({"JPEG", "PNG", "WEBP"})


class InvalidImage(ValueError):
    """Image refusée avant l'analyse."""


def load_image_safely(data: bytes) -> Image.Image:
    """Vérifie la taille, le format réel et les dimensions avant de décoder les pixels.

    `Image.open` lit l'en-tête sans charger l'image; on peut donc vérifier ses dimensions d'abord."""
    if not data:
        raise InvalidImage("fichier vide")
    if len(data) > MAX_BYTES:
        raise InvalidImage("fichier trop lourd")
    try:
        probe = Image.open(io.BytesIO(data))
        fmt, (width, height) = probe.format, probe.size
    except (UnidentifiedImageError, OSError) as exc:
        raise InvalidImage("contenu qui n'est pas une image") from exc
    if fmt not in ALLOWED_FORMATS:
        raise InvalidImage(f"format non accepté : {fmt}")
    if width * height > MAX_PIXELS:
        raise InvalidImage("dimensions excessives")
    try:
        image = Image.open(io.BytesIO(data))
        image.load()
    except (OSError, SyntaxError, Image.DecompressionBombError) as exc:
        raise InvalidImage("image corrompue") from exc
    return image


REMOTE_MAX_SIDE = 1024
REMOTE_JPEG_QUALITY = 85


def prepare_for_remote(image: Image.Image) -> bytes:
    """Prépare un JPEG de 1024 px maximum et retire ses métadonnées avant l'envoi.

    L'image est plus légère, et le ré-encodage supprime notamment les données EXIF comme le GPS
    ou le modèle du téléphone."""
    rgb = ImageOps.exif_transpose(image).convert("RGB")
    rgb.thumbnail((REMOTE_MAX_SIDE, REMOTE_MAX_SIDE), Image.Resampling.LANCZOS)
    buffer = io.BytesIO()
    rgb.save(buffer, "JPEG", quality=REMOTE_JPEG_QUALITY)
    return buffer.getvalue()
