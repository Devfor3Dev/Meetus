"""Netteté et luminosité d'une photo, sans modèle : un laplacien et une moyenne."""
from __future__ import annotations

import numpy as np
from PIL import Image, ImageOps

MIN_SIDE = 3
ANALYSIS_SIDE = 256  # La miniature rend la mesure comparable quelle que soit la résolution d'origine.


def to_gray(image: Image.Image) -> np.ndarray:
    gray = ImageOps.exif_transpose(image).convert("L")
    if min(gray.size) < MIN_SIDE:
        raise ValueError("image trop petite pour être analysée")
    gray.thumbnail((ANALYSIS_SIDE, ANALYSIS_SIDE), Image.Resampling.LANCZOS)
    return np.asarray(gray, dtype=np.float32)


def sharpness(gray: np.ndarray) -> float:
    """La variance du laplacien baisse quand les contours sont flous."""
    if min(gray.shape) < MIN_SIDE:
        raise ValueError("image trop petite pour être analysée")
    lap = (
        gray[:-2, 1:-1] + gray[2:, 1:-1] + gray[1:-1, :-2] + gray[1:-1, 2:] - 4.0 * gray[1:-1, 1:-1]
    )
    return float(lap.var())


def brightness(gray: np.ndarray) -> float:
    return float(gray.mean())
