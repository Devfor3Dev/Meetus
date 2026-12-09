"""Application Celery. Démarrer un worker : `celery -A Loveline worker -l info`, et le planificateur
des tâches périodiques (pipeline de données) : `celery -A Loveline beat -l info`."""
import os

from celery import Celery

os.environ.setdefault("DJANGO_SETTINGS_MODULE", "Loveline.settings")

app = Celery("loveline")
app.config_from_object("django.conf:settings", namespace="CELERY")
app.autodiscover_tasks()
