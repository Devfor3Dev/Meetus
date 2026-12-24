"""
Agrège les stats par profil et par jour.
Si par exemple vous lui passez des lignes brutes, vous verrez que ça va vous sortir des compteurs.
"""
from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass, field
from datetime import date


@dataclass(frozen=True)
class ImpressionRow:
    shown_id: int
    day: date
    decision: str  # "like", "super_like", "dislike" ou ""


@dataclass(frozen=True)
class EventRow:
    shown_id: int
    day: date
    type: str
    dwell_ms: int = 0


@dataclass
class DailyCounts:
    impressions: int = 0
    likes: int = 0
    passes: int = 0
    video_plays: int = 0
    video_completes: int = 0
    dwell_ms_total: int = 0

    def as_dict(self) -> dict[str, int]:
        return {k: getattr(self, k) for k in self.__dataclass_fields__}


def aggregate(impressions: Iterable[ImpressionRow], events: Iterable[EventRow]) -> dict[tuple[int, date], DailyCounts]:
    """
    Compteurs par (profil, jour).
    On compte les swipes sur le jour où le profil a été affiché,
    et non quand l'utilisateur a pris a décidé de swiper ou liker : si un like arrive le lendemain,
    ça met à jour la ligne de la veille.
    Comme ça, quand on recalcule sur les derniers jours, on tombe sur les mêmes chiffres.
    """


    out: dict[tuple[int, date], DailyCounts] = {}

    for row in impressions:
        c = out.setdefault((row.shown_id, row.day), DailyCounts())
        c.impressions += 1

        if row.decision in ("like", "super_like"):
            c.likes += 1

        elif row.decision == "dislike":
            c.passes += 1

    for ev in events:
        c = out.setdefault((ev.shown_id, ev.day), DailyCounts())
        if ev.type == "video_play":
            c.video_plays += 1

        elif ev.type == "video_complete":
            c.video_completes += 1
        c.dwell_ms_total += max(0, ev.dwell_ms)
    return out
