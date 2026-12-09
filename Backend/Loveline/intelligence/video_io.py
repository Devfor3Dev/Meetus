"""Lit une vidéo avec ffprobe et ffmpeg, sans shell et avec un délai maximal."""
from __future__ import annotations

import io
import subprocess

from PIL import Image

from .video import MAX_BYTES, MAX_SECONDS

PROBE_TIMEOUT = 15
DECODE_TIMEOUT = 60


class InvalidVideo(ValueError):
    pass


def probe_duration(path: str) -> float:
    try:
        out = subprocess.run(
            ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
            capture_output=True, text=True, timeout=PROBE_TIMEOUT, check=True,
        ).stdout.strip()
        return float(out)
    except (subprocess.SubprocessError, ValueError) as exc:
        raise InvalidVideo("vidéo illisible") from exc


def extract_frames(path: str, size_bytes: int, fps: float = 1.0) -> list[Image.Image]:
    """Extrait au plus `fps` images par seconde, sans dépasser `MAX_SECONDS`; vérifie la durée avant le décodage."""
    if size_bytes > MAX_BYTES:
        raise InvalidVideo("vidéo trop lourde")
    if probe_duration(path) > MAX_SECONDS:
        raise InvalidVideo("vidéo trop longue")
    try:
        raw = subprocess.run(
            ["ffmpeg", "-v", "error", "-i", path, "-vf", f"fps={fps}", "-frames:v", str(int(MAX_SECONDS * fps)),
             "-f", "image2pipe", "-c:v", "mjpeg", "-"],
            capture_output=True, timeout=DECODE_TIMEOUT, check=True,
        ).stdout
    except subprocess.SubprocessError as exc:
        raise InvalidVideo("décodage impossible") from exc
    frames, marker = [], b"\xff\xd8"
    for chunk in raw.split(marker)[1:]:
        frames.append(Image.open(io.BytesIO(marker + chunk)).convert("RGB"))
    return frames
