from celery import shared_task

from . import services


@shared_task(name="analytics.run_pipeline", acks_late=True, soft_time_limit=3000, time_limit=3300)
def run_pipeline(name: str) -> str:
    return services.run_pipeline(name).status
