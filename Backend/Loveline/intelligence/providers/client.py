"""Client HTTP partagé par les fournisseurs : délais, reprises bornées et coupe-circuit.

Il centralise le comportement à adopter quand un fournisseur est lent ou indisponible.
"""
from __future__ import annotations

import json
import random
import secrets
import threading
import time
import urllib.error
import urllib.request
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from typing import Any, Protocol

MAX_RESPONSE_BYTES = 2 * 1024 * 1024


class RemoteError(Exception):
    pass


class RemoteUnavailable(RemoteError):
    """Le fournisseur est indisponible; une nouvelle tentative pourra réussir plus tard."""


class RemoteRejected(RemoteError):
    """Le fournisseur rejette la requête (clé invalide ou format incorrect); la renvoyer ne changera rien."""


class TransportError(Exception):
    """Délai dépassé ou connexion impossible."""


@dataclass(frozen=True)
class TransportResponse:
    status: int
    body: bytes


class Transport(Protocol):
    def post(self, url: str, headers: Mapping[str, str], body: bytes, timeout: float) -> TransportResponse: ...


class UrllibTransport:
    """Transport sans dépendance; seules les URL HTTPS sont acceptées."""

    def post(self, url: str, headers: Mapping[str, str], body: bytes, timeout: float) -> TransportResponse:
        if not url.startswith("https://"):
            raise ValueError("seules les URL https:// sont autorisées")
        request = urllib.request.Request(url, data=body, headers=dict(headers), method="POST")
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:  # noqa: S310 (https vérifié)
                return TransportResponse(response.status, response.read(MAX_RESPONSE_BYTES))
        except urllib.error.HTTPError as exc:
            return TransportResponse(exc.code, exc.read(MAX_RESPONSE_BYTES))
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            raise TransportError(str(exc)) from exc


@dataclass(frozen=True)
class RetryPolicy:
    max_attempts: int = 3
    base_delay: float = 0.5
    max_delay: float = 8.0
    timeout: float = 20.0
    retry_statuses: frozenset[int] = frozenset({408, 409, 429, 500, 502, 503, 504, 529})

    def __post_init__(self) -> None:
        if self.max_attempts < 1 or self.timeout <= 0 or self.base_delay < 0:
            raise ValueError("politique de reprise invalide")


class CircuitBreaker:
    """Après `failure_threshold` échecs, bloque les appels pendant `cooldown`, puis en autorise un seul."""

    def __init__(self, failure_threshold: int = 5, cooldown: float = 30.0, clock: Callable[[], float] = time.monotonic):
        self._threshold, self._cooldown, self._clock = failure_threshold, cooldown, clock
        self._failures = 0
        self._opened_at: float | None = None
        self._lock = threading.Lock()

    def allow(self) -> bool:
        with self._lock:
            if self._opened_at is None:
                return True
            if self._clock() - self._opened_at >= self._cooldown:
                self._opened_at = self._clock()  # demi-ouvert : un seul essai par période
                return True
            return False

    def record_success(self) -> None:
        with self._lock:
            self._failures, self._opened_at = 0, None

    def record_failure(self) -> None:
        with self._lock:
            self._failures += 1
            if self._failures >= self._threshold:
                self._opened_at = self._clock()


def encode_multipart(
    fields: Mapping[str, str],
    files: Mapping[str, tuple[str, bytes, str]],
    new_boundary: Callable[[], str] = lambda: secrets.token_hex(16),
) -> tuple[bytes, str]:
    """Construit le corps multipart et son en-tête `Content-Type`.

    Les noms sont vérifiés pour éviter l'injection d'en-têtes. La frontière est générée au hasard
    et changée si elle apparaît dans les données.
    """
    def check(token: str) -> str:
        if not token or any(c in token for c in '"\r\n'):
            raise ValueError(f"nom invalide pour un champ multipart : {token!r}")
        return token

    chunks_of = []
    for name, value in fields.items():
        chunks_of.append((f'Content-Disposition: form-data; name="{check(name)}"', value.encode("utf-8")))
    for name, (filename, data, content_type) in files.items():
        check(content_type)
        chunks_of.append((
            f'Content-Disposition: form-data; name="{check(name)}"; filename="{check(filename)}"\r\n'
            f"Content-Type: {content_type}",
            data,
        ))
    while True:
        boundary = new_boundary().encode("ascii")
        if not any(boundary in payload for _, payload in chunks_of):
            break
    body = bytearray()
    for header, payload in chunks_of:
        body += b"--" + boundary + b"\r\n" + header.encode("utf-8") + b"\r\n\r\n" + payload + b"\r\n"
    body += b"--" + boundary + b"--\r\n"
    return bytes(body), f"multipart/form-data; boundary={boundary.decode('ascii')}"


class RemoteCaller:
    def __init__(
        self,
        transport: Transport | None = None,
        policy: RetryPolicy = RetryPolicy(),
        breaker: CircuitBreaker | None = None,
        sleep: Callable[[float], None] = time.sleep,
        rng: random.Random | None = None,
    ) -> None:
        self._transport = transport or UrllibTransport()
        self._policy = policy
        self._breaker = breaker or CircuitBreaker()
        self._sleep = sleep
        self._rng = rng or random.Random()

    def post_json(self, url: str, headers: Mapping[str, str], payload: Mapping[str, Any]) -> dict[str, Any]:
        return self._send(url, headers, json.dumps(payload).encode("utf-8"))

    def post_multipart(
        self,
        url: str,
        headers: Mapping[str, str],
        fields: Mapping[str, str],
        files: Mapping[str, tuple[str, bytes, str]],
    ) -> dict[str, Any]:
        body, content_type = encode_multipart(fields, files)
        return self._send(url, {**headers, "content-type": content_type}, body)

    def _send(self, url: str, headers: Mapping[str, str], body: bytes) -> dict[str, Any]:
        last_error = "aucune tentative"
        for attempt in range(self._policy.max_attempts):
            if not self._breaker.allow():
                raise RemoteUnavailable("coupe-circuit ouvert")
            if attempt:
                ceiling = min(self._policy.max_delay, self._policy.base_delay * 2 ** attempt)
                self._sleep(self._rng.uniform(0, ceiling))  # Le délai aléatoire évite que les workers repartent ensemble.
            try:
                response = self._transport.post(url, headers, body, self._policy.timeout)
            except TransportError as exc:
                last_error = f"transport : {exc}"
                self._breaker.record_failure()
                continue
            if response.status in self._policy.retry_statuses:
                last_error = f"statut {response.status}"
                self._breaker.record_failure()
                continue
            if not 200 <= response.status < 300:
                # Un refus définitif du fournisseur ne compte pas comme une panne temporaire.
                raise RemoteRejected(f"statut {response.status}")
            try:
                data = json.loads(response.body)
            except ValueError:
                last_error = "réponse non JSON"  # Une passerelle peut renvoyer du HTML avec un statut 200.
                self._breaker.record_failure()
                continue
            if not isinstance(data, dict):
                raise RemoteRejected("réponse JSON inattendue")
            self._breaker.record_success()
            return data
        raise RemoteUnavailable(last_error)
