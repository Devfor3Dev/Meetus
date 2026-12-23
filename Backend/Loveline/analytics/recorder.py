"""
Écrit les events dans les logs.
Comme on importe seulement `analytics.models`,
 les autres apps (genre `feed`) peuvent appeler ça tranquillement sans se taper d'import circulaire.
"""

from __future__ import annotations

import uuid
from datetime import datetime

from django.utils import timezone

from . import events
from .models import Event


def record_server_event(user, type: str, *, request_id=None, subject_id=None, payload: dict | None = None) -> Event:

    """Enregistre un event directement côté back : les données sont fiables, datées par le serveur,
et on lui file un nouvel ID à chaque fois pour pas créer de doublons si l'appel repasse."""

     now = timezone.now()
        return Event.objects.create(
            event_id=uuid.uuid4(), user=user, type=type, source="server", occurred_at=now, received_at=now,
            request_id=request_id, subject_id=subject_id, payload=payload or {}, schema_version=events.SCHEMA_VERSION,
        )


def ingest_batch(user, raw_events: object, now: datetime | None = None) -> dict:
       """
       Valide et stocke un batch d'events envoyés par l'app.
       Si l'app renvoie le même batch (genre coupure réseau et nouvel essai), ça ne crée pas de doublon vu que l'ID de l'event est unique.
       Renvoie le détail pour que l'app sache quoi vider de sa file d'attente.
       """
    
        now = now or timezone.now()
        accepted, rejected = events.validate_batch(raw_events, now)
    
        ids = [a.event_id for a in accepted]
        known = set(Event.objects.filter(event_id__in=ids).values_list("event_id", flat=True))
        fresh = [a for a in accepted if a.event_id not in known]
    
        Event.objects.bulk_create(
            [
                Event(
                    event_id=a.event_id, user=user, type=a.type, source="app", occurred_at=a.occurred_at, received_at=now,
                    request_id=a.request_id, subject_id=a.subject_id, payload=a.payload, schema_version=events.SCHEMA_VERSION,
                )
                for a in fresh
            ],
            ignore_conflicts=True,  # Si le même batch arrive deux fois en même temps (race condition), la contrainte d'unicité en BDD fait le tri.
    
        )
        return {
            "accepted": len(fresh),
            "duplicates": len(accepted) - len(fresh),
            "rejected": [{"index": r.index, "code": r.code} for r in rejected],
        }
