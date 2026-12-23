"""
Lance un pipeline par son nom et enregistre son résultat.
"""

from __future__ import annotations

from django.utils import timezone

from . import pipeline, quality, stages
from .models import PipelineRun


def run_pipeline(name: str) -> PipelineRun:
    """
    Lance le pipeline `nightly` ou `weekly` et renvoie le détail de l'exécution.
    Ça ne lève pas d'exception si une étape plante par ce que l'erreur est directement enregistrée dans le résultat.
    """
    if name not in stages.PIPELINES:
        raise ValueError(f"pipeline inconnu : {name} (choix : {', '.join(stages.PIPELINES)})")
    run = PipelineRun.objects.create(name=name)

    context: dict = {"issues": []}

    results = pipeline.run_stages(stages.PIPELINES[name], context)
    run.stages = [r.as_dict() for r in results]

    run.issues = [i.as_dict() for i in quality.run_checks(context.get("issues", []))]
    run.status = pipeline.overall_status(results)
    run.finished_at = timezone.now()
    run.save()

    return run
