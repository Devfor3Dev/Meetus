"""Médias de profil : réception et traitement. La logique de fichiers est dans media_pipeline.py."""
from __future__ import annotations

import logging
import tempfile
from pathlib import Path

from django.core.files import File
from django.core.files.base import ContentFile
from django.db import IntegrityError, transaction

from . import media_pipeline as pipeline
from . import media_rules
from .models import ProfileMedia

log = logging.getLogger(__name__)


class MediaRejected(Exception):
    def __init__(self, code: str) -> None:
        super().__init__(code)
        self.code = code


def add_media(user, kind: str, uploaded) -> ProfileMedia:
    """Reçoit un fichier, le range à la première place libre et planifie son traitement.
    Lève `MediaRejected` avec un code stable (le même que l'API d'essai)."""
    if kind not in {"video", "photo"}:
        raise MediaRejected("validation_error")
    head = uploaded.read(32)
    uploaded.seek(0)
    problem = media_rules.validate_upload(kind, uploaded.name, uploaded.size, head)
    if problem:
        raise MediaRejected(problem)

    limit = media_rules.MAX_VIDEOS if kind == "video" else media_rules.MAX_PHOTOS
    with transaction.atomic():
        taken = set(ProfileMedia.objects.select_for_update().filter(user=user, kind=kind).values_list("position", flat=True))
        free = next((i for i in range(limit) if i not in taken), None)
        if free is None:
            raise MediaRejected("media_limit_reached")
        try:
            media = ProfileMedia.objects.create(user=user, kind=kind, position=free, original=uploaded, size_bytes=uploaded.size)
        except IntegrityError as exc:  # deux envois simultanés sur la même case
            raise MediaRejected("media_limit_reached") from exc
        transaction.on_commit(lambda: _schedule(media.pk))
    return media


def _schedule(media_id: int) -> None:
    from Loveline.jobs import run_later

    run_later("users.process_media", process_media, media_id)


def process_media(media_id: int) -> str:
    """Produit la version diffusable. Idempotent : relancer sur un média prêt ne fait rien, un échec
    est noté sur le média au lieu de remonter, pour ne pas relancer une tâche qui échouera toujours."""
    media = ProfileMedia.objects.get(pk=media_id)
    if media.status == ProfileMedia.Status.READY:
        return media.status
    media.status = ProfileMedia.Status.PROCESSING
    media.failure_code = ""
    media.save(update_fields=["status", "failure_code"])

    try:
        if media.kind == ProfileMedia.Kind.VIDEO:
            _process_video(media)
        else:
            _process_photo(media)
        media.status = ProfileMedia.Status.READY
    except pipeline.MediaError as exc:
        log.warning("media %s refusé : %s", media_id, exc.code)
        media.status = ProfileMedia.Status.FAILED
        media.failure_code = exc.code
    media.save()
    return media.status


def _process_video(media: ProfileMedia) -> None:
    info = pipeline.probe(media.original.path)
    pipeline.validate_probe(info)
    with tempfile.TemporaryDirectory() as tmp:
        out, thumb = str(Path(tmp, "stream.mp4")), str(Path(tmp, "thumb.jpg"))
        result = pipeline.transcode_video(media.original.path, out)
        pipeline.make_thumbnail(out, thumb, result.duration)
        with open(out, "rb") as f_out, open(thumb, "rb") as f_thumb:
            media.stream.save("stream.mp4", File(f_out), save=False)
            media.thumbnail.save("thumb.jpg", File(f_thumb), save=False)
    media.duration_ms = int(result.duration * 1000)
    media.size_bytes = result.size_bytes


def _process_photo(media: ProfileMedia) -> None:
    with media.original.open("rb") as f:
        data = pipeline.process_photo(f.read())
    media.stream.save("display.jpg", ContentFile(data), save=False)
    media.size_bytes = len(data)
