"""Lance un travail tout de suite ou plus tard, selon la configuration.

`ASYNC_JOBS = False` (par défaut) : le travail s'exécute sur place, sans Redis ni Celery. Pratique en
développement et pour les tests. `ASYNC_JOBS = True` : la tâche Celery du même nom est envoyée au broker.
Le nom (ex. "users.process_media") évite d'importer le module de tâches, donc Celery, quand on n'en a pas besoin.
"""
from __future__ import annotations

from collections.abc import Callable

from django.conf import settings


def run_later(task_name: str, func: Callable, *args, **kwargs) -> None:
    if getattr(settings, "ASYNC_JOBS", False):
        from celery import current_app

        current_app.send_task(task_name, args=args, kwargs=kwargs)
    else:
        func(*args, **kwargs)
