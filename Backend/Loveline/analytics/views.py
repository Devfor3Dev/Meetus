"""POST /events/ : l'application envoie ses signaux par paquets."""
from __future__ import annotations

from django.http import JsonResponse

from Loveline.api import ApiError, json_endpoint, read_json

from . import events, recorder


@json_endpoint("POST")
def ingest(request):
    body = read_json(request)

    try:
        result = recorder.ingest_batch(request.user, body.get("events"))
    except events.BatchTooLarge as exc:
        raise ApiError("batch_too_large", str(exc), 413) from exc
    except ValueError as exc:
        raise ApiError("validation_error", str(exc), 422) from exc
    return JsonResponse(result)
