"""Limites des médias de profil. Les mêmes que dans l'application et que dans l'API d'essai."""
from __future__ import annotations

import os

MB = 1024 * 1024
MAX_VIDEOS = 5
MAX_PHOTOS = 5
MAX_VIDEO_BYTES = 20 * MB
MAX_PHOTO_BYTES = 10 * MB
MAX_VIDEO_SECONDS = 20
VIDEO_EXTENSIONS = {"mp4", "m4v", "mov"}
PHOTO_EXTENSIONS = {"jpg", "jpeg", "png", "gif"}


def extension(filename: str) -> str:
    return os.path.splitext(filename)[1].lstrip(".").lower()


def sniff(head: bytes) -> str | None:
    """Type réel d'après les premiers octets : l'extension et le type envoyé par le client ne
    prouvent rien."""
    if head.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if head.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if head[:6] in (b"GIF87a", b"GIF89a"):
        return "image/gif"
    if len(head) >= 12 and head[4:8] == b"ftyp":
        return "video/mp4"
    return None


def validate_upload(kind: str, filename: str, size: int, head: bytes) -> str | None:
    """Code d'erreur, ou None si le fichier est acceptable. La durée d'une vidéo est contrôlée
    ensuite, avec ffprobe, au moment du traitement."""
    is_video = kind == "video"
    if extension(filename) not in (VIDEO_EXTENSIONS if is_video else PHOTO_EXTENSIONS):
        return "unsupported_media"
    if size <= 0:
        return "empty_file"
    if size > (MAX_VIDEO_BYTES if is_video else MAX_PHOTO_BYTES):
        return "file_too_large"
    detected = sniff(head)
    if detected is None or (is_video and detected != "video/mp4") or (not is_video and detected == "video/mp4"):
        return "unsupported_media"
    return None
