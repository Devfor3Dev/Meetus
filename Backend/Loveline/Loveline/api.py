"""Outils communs aux vues JSON : méthode, authentification, corps, format d'erreur.

Le format d'erreur est celui du contrat de l'API d'essai : `{"error": {"code", "message"}}`.
L'authentification elle-même (jeton Bearer) est branchée par l'équipe : ces vues lisent seulement
`request.user`. Les vues sont exemptées de CSRF parce qu'une API à jeton Bearer n'utilise pas de
cookie de session ; si on utilisait les sessions Django, il faudrait retirer `csrf_exempt`.
"""
from __future__ import annotations

import json
from collections.abc import Callable
from functools import wraps

from django.http import HttpRequest, JsonResponse
from django.views.decorators.csrf import csrf_exempt

MAX_BODY_BYTES = 256 * 1024


class ApiError(Exception):
    def __init__(self, code: str, message: str, status: int = 400) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.status = status


def error_response(code: str, message: str, status: int) -> JsonResponse:
    return JsonResponse({"error": {"code": code, "message": message}}, status=status)


def read_json(request: HttpRequest) -> dict:
    if len(request.body) > MAX_BODY_BYTES:
        raise ApiError("payload_too_large", "Corps de requête trop gros.", 413)
    try:
        data = json.loads(request.body or b"{}")
    except ValueError as exc:
        raise ApiError("validation_error", "Le corps doit être du JSON valide.", 422) from exc
    if not isinstance(data, dict):
        raise ApiError("validation_error", "Le corps doit être un objet JSON.", 422)
    return data


def json_endpoint(*methods: str, auth: bool = True) -> Callable:
    """Décorateur : refuse les autres méthodes (405), les anonymes (401) et traduit `ApiError`."""
    allowed = {m.upper() for m in methods}

    def decorator(view: Callable) -> Callable:
        @csrf_exempt
        @wraps(view)
        def wrapper(request: HttpRequest, *args, **kwargs):
            if request.method not in allowed:
                response = error_response("method_not_allowed", "Méthode non autorisée.", 405)
                response["Allow"] = ", ".join(sorted(allowed))
                return response
            if auth and not request.user.is_authenticated:
                return error_response("not_authenticated", "Connexion requise.", 401)
            try:
                return view(request, *args, **kwargs)
            except ApiError as exc:
                return error_response(exc.code, exc.message, exc.status)

        return wrapper

    return decorator
