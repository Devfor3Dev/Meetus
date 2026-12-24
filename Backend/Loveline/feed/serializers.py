"""
Formatte les profils du feed en JSON à partir des objets déjà chargés en mémoire.
"""
from __future__ import annotations

from collections.abc import Callable

from users import badges


def badge_payload(user) -> dict | None:
    info = badges.resolve(
        is_team_member=user.is_team_member,
        plan=user.status,
        verified=user.verification_status == "approved",
    )
    return None if info is None else {"kind": info.kind.value, "label": info.label}


def media_payload(media, url_for: Callable[[object], str]) -> dict:
    return {
        "id": media.pk,
        "kind": media.kind,
        "url": url_for(media.stream),
        "thumbnail_url": url_for(media.thumbnail) if media.thumbnail else None,
        "duration_ms": media.duration_ms,
    }


def profile_payload(user, media_in_order, url_for: Callable[[object], str]) -> dict:
    return {
        "id": user.pk,
        "first_name": user.first_name,
        "age": user.age,
        "bio": user.bio,
        "filiere": {"id": user.filiere.slug, "name": user.filiere.name} if user.filiere else None,
        "interests": [{"id": i.slug or str(i.pk), "label": i.name} for i in user.interests.all()],
        "verified": user.verification_status == "approved",
        "badge": badge_payload(user),
        "media": [media_payload(m, url_for) for m in media_in_order],
    }


def item_payload(item, url_for: Callable[[object], str]) -> dict:
    return {
        "impression_id": item.impression.pk,
        "profile": profile_payload(item.user, item.media, url_for),
        "super_liked_you": item.super_liked_you,
    }
