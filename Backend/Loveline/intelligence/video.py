"""Choix des images à analyser dans une vidéo de profil."""
from __future__ import annotations

from .phash import hamming

MAX_SECONDS = 30
MAX_BYTES = 50 * 1024 * 1024


def pick_keyframes(hashes: list[int], max_frames: int = 8, min_distance: int = 10) -> list[int]:
    """Garde la première image, puis celles dont l'empreinte diffère d'au moins `min_distance` bits des images retenues."""
    if max_frames < 1:
        raise ValueError("max_frames doit être >= 1")
    chosen: list[int] = []
    for index, value in enumerate(hashes):
        if len(chosen) == max_frames:
            break
        if all(hamming(value, hashes[c]) >= min_distance for c in chosen):
            chosen.append(index)
    return chosen
