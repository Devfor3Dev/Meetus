"""Tâches Celery de l'app users."""
from celery import shared_task

from . import services


@shared_task(name="users.process_media", bind=True, acks_late=True, max_retries=2, soft_time_limit=150, time_limit=180)
def process_media(self, media_id: int) -> str:
    try:
        return services.process_media(media_id)
    except OSError as exc:  # stockage momentanément indisponible
        raise self.retry(exc=exc, countdown=2 ** self.request.retries * 10)
