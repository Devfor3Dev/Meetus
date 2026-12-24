"""Tâches Celery de modération; une même tâche ne crée pas deux dossiers pour un contenu."""
from __future__ import annotations

from celery import shared_task

from . import services


@shared_task(bind=True, acks_late=True, max_retries=3, soft_time_limit=60, time_limit=90)
def analyse_profile_picture(self, user_id: int) -> str | None:
    try:
        case = services.moderate_profile_picture(user_id)
    except OSError as exc:  # Stockage indisponible : nouvelle tentative avec un délai croissant.
        raise self.retry(exc=exc, countdown=2 ** self.request.retries * 5)
    return case.verdict if case else None


@shared_task(bind=True, acks_late=True, max_retries=3, soft_time_limit=30, time_limit=45)
def analyse_bio(self, user_id: int, text: str) -> str:
    return services.moderate_bio(user_id, text).verdict


@shared_task(name="intelligence.refresh_taste_vector", acks_late=True, soft_time_limit=30, time_limit=45)
def refresh_taste_vector(user_id: int) -> None:
    from . import taste

    taste.refresh_taste_vector(user_id)
