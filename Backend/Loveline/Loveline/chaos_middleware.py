"""
Middleware de Chaos Engineering pour Django.
Activé si CHAOS_ENABLED=True dans l'environnement ou si le header X-Chaos-Mode est fourni.
Injecte des exceptions DB, des latences artificielles et des erreurs réseau simulées.
"""
from __future__ import annotations

import os
import random
import time
from django.db import IntegrityError, OperationalError
from django.http import HttpRequest, HttpResponse, JsonResponse


class ChaosEngineeringMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response
        self.enabled = os.getenv("CHAOS_ENABLED", "false").lower() in ("true", "1", "yes")

    def __call__(self, request: HttpRequest) -> HttpResponse:
        chaos_header = request.headers.get("X-Chaos-Mode", "").lower()

        # Si le chaos n'est pas activé ni demandé par header, passer la requête normalement
        if not self.enabled and not chaos_header:
            return self.get_response(request)

        # 1. Injection de latence / Saturation de thread (Slowdown)
        if chaos_header == "latency" or (self.enabled and random.random() < 0.05):
            delay = random.uniform(1.0, 4.0) if self.enabled else 2.0
            time.sleep(delay)

        # 2. Injection d'erreur de base de données (Deadlock / Lock timeout)
        if chaos_header == "db-lock" or (self.enabled and random.random() < 0.02):
            raise OperationalError("[CHAOS] OperationalError: deadlock detected / lock timeout")

        # 3. Injection d'erreur d'intégrité (Rupture de contrainte)
        if chaos_header == "db-integrity" or (self.enabled and random.random() < 0.02):
            raise IntegrityError("[CHAOS] IntegrityError: duplicate key value violates unique constraint")

        # 4. Injection d'erreur 500 inattendue
        if chaos_header == "server-error" or (self.enabled and random.random() < 0.01):
            return JsonResponse(
                {"error": {"code": "chaos_failure", "message": "Chaos Engineering Injected Failure"}},
                status=500,
            )

        response = self.get_response(request)
        return response
