"""Traitement des médias envoyés : ce qui part sur le téléphone des autres n'est jamais l'original.

Pourquoi : une vidéo de 20 Mo coûte cher en data mobile et rend le swipe lent. On produit donc une
version légère (environ 2 Mo pour 20 s) et une vignette. Pour les photos, on réduit la taille et on
SUPPRIME les métadonnées EXIF, qui contiennent souvent la position GPS de la personne.

Ce module ne dépend pas de Django. Les fonctions `build_*` et `parse_*` sont pures ; `probe`,
`transcode_video` et `thumbnail` lancent `ffmpeg` et `ffprobe`, qui doivent être installés sur le serveur.
"""
from __future__ import annotations

import io
import json
import os
import subprocess
from dataclasses import dataclass
from pathlib import Path

from .media_rules import MAX_VIDEO_BYTES, MAX_VIDEO_SECONDS

MAX_SHORT_SIDE = 480
MAX_PHOTO_SIDE = 1440
TARGET_STREAM_BYTES = int(2.5 * 1024 * 1024)
# (crf, débit maximal en kbit/s) : on recommence plus bas tant que le fichier reste trop lourd.
QUALITY_LADDER = ((28, 800), (32, 500), (35, 350))
DURATION_TOLERANCE = 0.6  # les conteneurs arrondissent : 20,4 s reste une vidéo de 20 s


class MediaError(Exception):
    """Fichier refusé ou illisible. `code` est stable, `message` se montre à l'utilisateur."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(message)
        self.code = code
        self.message = message


@dataclass(frozen=True)
class ProbeInfo:
    duration: float
    width: int
    height: int
    video_codec: str
    has_audio: bool
    size_bytes: int


def parse_probe(raw: str) -> ProbeInfo:
    try:
        data = json.loads(raw)
        streams = data.get("streams", [])
        video = next((s for s in streams if s.get("codec_type") == "video"), None)
        if video is None:
            raise MediaError("no_video_stream", "Ce fichier ne contient pas de vidéo.")
        fmt = data.get("format", {})
        duration = float(fmt.get("duration") or video.get("duration") or 0)
        return ProbeInfo(
            duration=duration,
            width=int(video.get("width", 0)),
            height=int(video.get("height", 0)),
            video_codec=str(video.get("codec_name", "")),
            has_audio=any(s.get("codec_type") == "audio" for s in streams),
            size_bytes=int(fmt.get("size", 0)),
        )
    except (ValueError, TypeError, KeyError) as exc:
        raise MediaError("unreadable_media", "Cette vidéo est illisible.") from exc


def validate_probe(info: ProbeInfo) -> None:
    if info.width < 1 or info.height < 1 or info.duration <= 0:
        raise MediaError("unreadable_media", "Cette vidéo est illisible.")
    if info.duration > MAX_VIDEO_SECONDS + DURATION_TOLERANCE:
        raise MediaError("video_too_long", f"Vidéo trop longue : {MAX_VIDEO_SECONDS} secondes au maximum.")
    if info.size_bytes > MAX_VIDEO_BYTES:
        raise MediaError("file_too_large", "Fichier trop lourd.")


def build_probe_args(src: str) -> list[str]:
    return ["ffprobe", "-v", "error", "-print_format", "json", "-show_format", "-show_streams", src]


def build_transcode_args(src: str, dst: str, *, crf: int, maxrate_k: int) -> list[str]:
    """H.264 profil main, côté court limité à 480 px, 30 images/s au plus, AAC 64 kbit/s, `faststart` (l'index
    en tête de fichier : la lecture commence avant la fin du téléchargement, ce qui compte sur une
    connexion lente). `-2` garde des dimensions paires, exigées par H.264. La rotation du téléphone est
    appliquée automatiquement par ffmpeg."""
    scale = (
        f"scale='if(gt(iw,ih),-2,min({MAX_SHORT_SIDE},iw))':'if(gt(iw,ih),min({MAX_SHORT_SIDE},ih),-2)',fps=fps=30:round=down"
    )
    return [
        "ffmpeg", "-y", "-v", "error", "-i", src,
        "-t", str(MAX_VIDEO_SECONDS + 1),
        "-vf", scale,
        "-c:v", "libx264", "-profile:v", "main", "-pix_fmt", "yuv420p", "-preset", "veryfast",
        "-crf", str(crf), "-maxrate", f"{maxrate_k}k", "-bufsize", f"{maxrate_k * 2}k",
        "-c:a", "aac", "-b:a", "64k", "-ac", "2",
        "-movflags", "+faststart",
        dst,
    ]


def build_thumbnail_args(src: str, dst: str, *, at_seconds: float) -> list[str]:
    return [
        "ffmpeg", "-y", "-v", "error", "-ss", f"{at_seconds:.2f}", "-i", src,
        "-frames:v", "1",
        "-vf", f"scale='if(gt(iw,ih),-2,min({MAX_SHORT_SIDE},iw))':'if(gt(iw,ih),min({MAX_SHORT_SIDE},ih),-2)'",
        "-q:v", "4", dst,
    ]


def thumbnail_time(duration: float) -> float:
    """Une image à 0,5 s, ou au milieu pour une vidéo plus courte : la toute première image est souvent noire."""
    return min(0.5, max(duration / 2, 0.0))


def _run(args: list[str], timeout: int) -> str:
    try:
        done = subprocess.run(args, capture_output=True, text=True, timeout=timeout, check=False)
    except FileNotFoundError as exc:
        raise MediaError("tool_missing", f"{args[0]} n'est pas installé sur le serveur.") from exc
    except subprocess.TimeoutExpired as exc:
        raise MediaError("timeout", "Le traitement de la vidéo a pris trop de temps.") from exc
    if done.returncode != 0:
        raise MediaError("unreadable_media", "Cette vidéo est illisible.")
    return done.stdout


def probe(src: str) -> ProbeInfo:
    return parse_probe(_run(build_probe_args(src), timeout=30))


def transcode_video(src: str, dst: str) -> ProbeInfo:
    """Produit la version légère. Descend l'échelle de qualité tant que le fichier dépasse
    `TARGET_STREAM_BYTES`. Retourne les caractéristiques du fichier produit."""
    last = None
    for crf, maxrate in QUALITY_LADDER:
        _run(build_transcode_args(src, dst, crf=crf, maxrate_k=maxrate), timeout=120)
        last = probe(dst)
        if os.path.getsize(dst) <= TARGET_STREAM_BYTES:
            break
    assert last is not None
    return ProbeInfo(last.duration, last.width, last.height, last.video_codec, last.has_audio, os.path.getsize(dst))


def make_thumbnail(src: str, dst: str, duration: float) -> None:
    _run(build_thumbnail_args(src, dst, at_seconds=thumbnail_time(duration)), timeout=30)


def process_photo(data: bytes) -> bytes:
    """Photo prête à être diffusée : orientation corrigée, réduite, JPEG, SANS métadonnées EXIF (position
    GPS, modèle du téléphone). Un GIF garde son animation : il est renvoyé tel quel, à vérifier côté produit."""
    from PIL import Image, ImageOps

    try:
        image = Image.open(io.BytesIO(data))
        image.load()
    except Exception as exc:  # Pillow lève des erreurs de types variés sur un fichier abîmé
        raise MediaError("unreadable_media", "Cette image est illisible.") from exc
    if image.format == "GIF":
        return data
    image = ImageOps.exif_transpose(image)
    image.thumbnail((MAX_PHOTO_SIDE, MAX_PHOTO_SIDE))
    if image.mode not in ("RGB", "L"):
        background = Image.new("RGB", image.size, (255, 255, 255))
        background.paste(image, mask=image.getchannel("A") if "A" in image.getbands() else None)
        image = background
    out = io.BytesIO()
    image.convert("RGB").save(out, format="JPEG", quality=82, optimize=True)  # pas d'argument exif : rien n'est écrit
    return out.getvalue()


def ensure_dir(path: str | os.PathLike[str]) -> None:
    Path(path).mkdir(parents=True, exist_ok=True)
