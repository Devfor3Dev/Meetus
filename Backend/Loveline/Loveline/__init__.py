# Charge Celery avec Django quand il est installé. Sans lui, tout fonctionne en mode synchrone
# (voir jobs.py).
try:
    from .celery import app as celery_app

    __all__ = ("celery_app",)
except ImportError:  # celery n'est pas installé : développement sans broker
    pass
