"""
Validation des events envoyés par l'app.

L'app envoie des batchs (jusqu'à 100 events) dès qu'elle capte du réseau. Quand on reçoit ça,
on contrôle le type, l'ID unique, le timestamp et les champs autorisés. Si un event est foireux,
on le rejette mais on accepte quand même le reste du batch.
"""

from __future__ import annotations

import json
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

MAX_BATCH = 100
MAX_PAYLOAD_BYTES = 2048
MAX_AGE = timedelta(days=7)
MAX_FUTURE = timedelta(minutes=5)
SCHEMA_VERSION = 1

# Champs autorisés par type : nom -> (min, max).
# On vire tout le reste pour pas que l'app balance n'importe quoi dans les logs.

_INT = (0, 3_600_000)

CLIENT_TYPES: dict[str, dict[str, tuple[int, int]]] = {
    "video_play": {"media_id": (1, 2**31), "position_ms": _INT},

    "video_pause": {"media_id": (1, 2**31), "position_ms": _INT},

    "video_complete": {"media_id": (1, 2**31), "watched_ms": _INT},

    "photo_view": {"media_id": (1, 2**31), "dwell_ms": _INT},

    "profile_open": {"dwell_ms": _INT},

    "session_start": {},

    "session_end": {"duration_ms": (0, 86_400_000)},
}
REQUIRED: dict[str, tuple[str, ...]] = {
    "video_play": ("media_id",),
    "video_pause": ("media_id",),
    "video_complete": ("media_id",),
    "photo_view": ("media_id",),
}
SERVER_TYPES = frozenset({"feed_request", "swipe"})


class BatchTooLarge(ValueError):
    pass


@dataclass(frozen=True)
class Accepted:
    index: int
    event_id: uuid.UUID
    type: str
    occurred_at: datetime
    request_id: uuid.UUID | None
    subject_id: int | None
    payload: dict


@dataclass(frozen=True)
class Rejected:
    index: int
    code: str


def _parse_time(value: object) -> datetime | None:
    if not isinstance(value, str):
        return None
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    return parsed if parsed.tzinfo else None  # Si le timestamp n'a pas de timezone, c'est trop flou : donc on rejette.



def _parse_uuid(value: object) -> uuid.UUID | None:
    if not isinstance(value, str):
        return None
    try:
        return uuid.UUID(value)
    except ValueError:
        return None


def _clean_payload(kind: str, raw: object) -> dict | None:
    if raw is None:
        raw = {}

    if not isinstance(raw, dict):
        return None

    if len(json.dumps(raw, default=str)) > MAX_PAYLOAD_BYTES:
        return None
    cleaned: dict[str, int] = {}

    for key, (low, high) in CLIENT_TYPES[kind].items():
        if key not in raw:
            continue
        value = raw[key]

        if isinstance(value, bool) or not isinstance(value, int) or not low <= value <= high:
            return None
        cleaned[key] = value

    if any(k not in cleaned for k in REQUIRED.get(kind, ())):
        return None
    return cleaned


def validate_batch(raw_events: object, now: datetime) -> tuple[list[Accepted], list[Rejected]]:
    if not isinstance(raw_events, list):
        raise ValueError("events doit être une liste")
    if len(raw_events) > MAX_BATCH:
        raise BatchTooLarge(f"{MAX_BATCH} événements au maximum par paquet")

    accepted: list[Accepted] = []
    rejected: list[Rejected] = []
    seen: set[uuid.UUID] = set()

    for index, raw in enumerate(raw_events):
        if not isinstance(raw, dict):
            rejected.append(Rejected(index, "not_an_object"))
            continue
        event_id = _parse_uuid(raw.get("event_id"))

        if event_id is None:
            rejected.append(Rejected(index, "bad_event_id"))
            continue
        kind = raw.get("type")

        if kind in SERVER_TYPES:
            rejected.append(Rejected(index, "server_only"))
            continue

        if kind not in CLIENT_TYPES:
            rejected.append(Rejected(index, "unknown_type"))
            continue
        occurred = _parse_time(raw.get("occurred_at"))

        if occurred is None:
            rejected.append(Rejected(index, "bad_timestamp"))
            continue
        occurred = occurred.astimezone(timezone.utc)

        if now - occurred > MAX_AGE:
            rejected.append(Rejected(index, "too_old"))
            continue
        if occurred - now > MAX_FUTURE:
            occurred = now  # Si l'horloge du téléphone est en avance, on cale sur l'heure du serveur.

        payload = _clean_payload(kind, raw.get("payload"))
        if payload is None:
            rejected.append(Rejected(index, "bad_payload"))
            continue
        request_id = None

        if raw.get("request_id") is not None:
            request_id = _parse_uuid(raw["request_id"])
            if request_id is None:
                rejected.append(Rejected(index, "bad_request_id"))
                continue
        subject = raw.get("subject_id")

        if subject is not None and (isinstance(subject, bool) or not isinstance(subject, int) or subject < 1):
            rejected.append(Rejected(index, "bad_subject"))
            continue

        if event_id in seen:
            rejected.append(Rejected(index, "duplicate_in_batch"))
            continue

        seen.add(event_id)
        accepted.append(Accepted(index, event_id, kind, occurred, request_id, subject, payload))
    return accepted, rejected
