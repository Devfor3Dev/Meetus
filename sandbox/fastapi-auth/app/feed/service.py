"""Données et opérations du fil de démonstration."""

import base64
import hashlib
import hmac
import json
import random
import uuid
from contextlib import suppress
from datetime import UTC, datetime, timedelta
from pathlib import Path

from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.errors import AppError
from app.profile.models import Media
from app.security import as_utc, utcnow
from app.users.models import User

from .models import (
    FeedAction,
    FeedBlock,
    FeedBoost,
    FeedEvent,
    FeedImpression,
    FeedMatch,
    FeedMediaId,
    FeedPreference,
    FeedProfileId,
    FeedReport,
)

_IN_FLIGHT = timedelta(minutes=15)
_RESURFACE_DAYS = 30
_MAX_APPEARANCES = 4
_REWIND_WINDOW = timedelta(seconds=30)
_REWINDS_PER_DAY = 1
_SUPER_LIKES_PER_DAY = 1
_BOOSTS_PER_MONTH = 1
_BOOST_MINUTES = 30
_ONLINE_WINDOW = timedelta(minutes=5)

_CLIENT_EVENTS: dict[str, dict[str, tuple[int, int]]] = {
    "video_play": {"media_id": (1, 2**31), "position_ms": (0, 3_600_000)},
    "video_pause": {"media_id": (1, 2**31), "position_ms": (0, 3_600_000)},
    "video_complete": {"media_id": (1, 2**31), "watched_ms": (0, 3_600_000)},
    "photo_view": {"media_id": (1, 2**31), "dwell_ms": (0, 3_600_000)},
    "profile_open": {"dwell_ms": (0, 3_600_000)},
    "session_start": {},
    "session_end": {"duration_ms": (0, 86_400_000)},
}
_REQUIRED_EVENT_FIELDS = {"video_play", "video_pause", "video_complete", "photo_view"}


def _count(db: Session, model: type, *criteria: object) -> int:
    query = select(func.count()).select_from(model)
    if criteria:
        query = query.where(*criteria)  # type: ignore[arg-type]
    return int(db.scalar(query) or 0)


def _public_id(db: Session, model: type, key: str, value: str) -> int:
    query = select(model).where(getattr(model, key) == value)
    identity = db.scalar(query)
    if identity is not None:
        return identity.id  # type: ignore[no-any-return, attr-defined]

    try:
        with db.begin_nested():
            identity = model(**{key: value})
            db.add(identity)
            db.flush()
    except IntegrityError:
        identity = db.scalar(query)
        if identity is None:
            raise
    return identity.id  # type: ignore[no-any-return, attr-defined]


def _profile_id(db: Session, user_id: str) -> int:
    return _public_id(db, FeedProfileId, "user_id", user_id)


def _media_id(db: Session, media_id: str) -> int:
    return _public_id(db, FeedMediaId, "media_id", media_id)


def _get_preference(db: Session, user_id: str) -> FeedPreference:
    preference = db.get(FeedPreference, user_id)
    if preference is None:
        preference = FeedPreference(user_id=user_id)
        db.add(preference)
        db.flush()
    return preference


def _preference_payload(preference: FeedPreference) -> dict[str, object]:
    return {
        "age_min": preference.age_min,
        "age_max": preference.age_max,
        "only_verified": preference.only_verified,
        "filieres": preference.filieres,
    }


def get_preferences(db: Session, user: User) -> dict[str, object]:
    result = _preference_payload(_get_preference(db, user.id))
    db.commit()
    return result


def update_preferences(db: Session, user: User, changes: dict[str, object]) -> dict[str, object]:
    preference = _get_preference(db, user.id)
    age_min = changes.get("age_min", preference.age_min)
    age_max = changes.get("age_max", preference.age_max)
    if age_min is None:
        age_min = preference.age_min
    if age_max is None:
        age_max = preference.age_max
    if age_min > age_max:  # type: ignore[operator]
        raise AppError("validation_error", "age_min doit être inférieur ou égal à age_max.", 422)

    preference.age_min = int(age_min)
    preference.age_max = int(age_max)
    if changes.get("only_verified") is not None:
        preference.only_verified = bool(changes["only_verified"])
    if changes.get("filieres") is not None:
        preference.filieres = list(changes["filieres"])  # type: ignore[arg-type]
    result = _preference_payload(preference)
    db.commit()
    return result


def _day_start(now: datetime) -> datetime:
    return now.astimezone(UTC).replace(hour=0, minute=0, second=0, microsecond=0)


def _month_start(now: datetime) -> datetime:
    return now.astimezone(UTC).replace(day=1, hour=0, minute=0, second=0, microsecond=0)


def entitlements_for(db: Session, user: User, now: datetime | None = None) -> dict[str, object]:
    now = now or utcnow()
    day_start, month_start = _day_start(now), _month_start(now)
    rewinds = _count(
        db,
        FeedAction,
        FeedAction.user_id == user.id,
        FeedAction.kind == "rewind",
        FeedAction.created_at >= day_start,
    )
    super_likes = _count(
        db,
        FeedImpression,
        FeedImpression.viewer_id == user.id,
        FeedImpression.decision == "super_like",
        FeedImpression.decided_at >= day_start,
    )
    boosts = _count(
        db, FeedBoost, FeedBoost.user_id == user.id, FeedBoost.started_at >= month_start
    )
    active_boost = db.scalar(
        select(FeedBoost)
        .where(
            FeedBoost.user_id == user.id,
            FeedBoost.started_at <= now,
            FeedBoost.ends_at > now,
        )
        .order_by(FeedBoost.ends_at.desc())
    )
    return {
        "plan": "medium",
        "rewind": {
            "allowed": rewinds < _REWINDS_PER_DAY,
            "limit": _REWINDS_PER_DAY,
            "remaining": max(_REWINDS_PER_DAY - rewinds, 0),
            "window_seconds": int(_REWIND_WINDOW.total_seconds()),
        },
        "super_likes": {
            "limit": _SUPER_LIKES_PER_DAY,
            "remaining": max(_SUPER_LIKES_PER_DAY - super_likes, 0),
        },
        "boost": {
            "limit": _BOOSTS_PER_MONTH,
            "remaining": max(_BOOSTS_PER_MONTH - boosts, 0),
            "minutes": _BOOST_MINUTES,
            "active_until": as_utc(active_boost.ends_at).isoformat() if active_boost else None,
        },
    }


def _server_event(
    db: Session,
    user: User,
    kind: str,
    now: datetime,
    *,
    request_id: str | None = None,
    subject_id: int | None = None,
    payload: dict[str, object] | None = None,
) -> None:
    db.add(
        FeedEvent(
            event_id=str(uuid.uuid4()),
            user_id=user.id,
            type=kind,
            source="server",
            occurred_at=now,
            received_at=now,
            request_id=request_id,
            subject_id=subject_id,
            payload_json=json.dumps(payload or {}),
        )
    )


def _media_token(media: Media, public_id: int, viewer_id: str, secret: str, now: datetime) -> str:
    claims = {
        "media_id": media.id,
        "profile_id": public_id,
        "viewer_id": viewer_id,
        "expires_at": int((now + timedelta(hours=1)).timestamp()),
    }
    encoded = (
        base64.urlsafe_b64encode(json.dumps(claims, separators=(",", ":"), sort_keys=True).encode())
        .decode()
        .rstrip("=")
    )
    signature = hmac.new(secret.encode(), encoded.encode(), hashlib.sha256).hexdigest()
    return f"{encoded}.{signature}"


def _read_media_token(token: str, secret: str, now: datetime) -> dict[str, object] | None:
    try:
        encoded, signature = token.split(".", 1)
        expected = hmac.new(secret.encode(), encoded.encode(), hashlib.sha256).hexdigest()
        if not hmac.compare_digest(signature, expected):
            return None
        data = base64.urlsafe_b64decode(encoded + "=" * (-len(encoded) % 4))
        claims = json.loads(data)
    except (ValueError, TypeError, json.JSONDecodeError):
        return None
    if not isinstance(claims, dict) or not isinstance(claims.get("expires_at"), int):
        return None
    if claims["expires_at"] <= int(now.timestamp()):
        return None
    return claims


def _current_decision(db: Session, viewer_id: str, shown_id: str) -> str | None:
    impression = db.scalar(
        select(FeedImpression)
        .where(
            FeedImpression.viewer_id == viewer_id,
            FeedImpression.shown_user_id == shown_id,
            FeedImpression.decided_at.is_not(None),
        )
        .order_by(FeedImpression.decided_at.desc(), FeedImpression.id.desc())
        .limit(1)
    )
    return impression.decision if impression else None


def _has_match(db: Session, first_id: str, second_id: str) -> bool:
    first = _current_decision(db, first_id, second_id)
    second = _current_decision(db, second_id, first_id)
    return first in {"like", "super_like"} and second in {"like", "super_like"}


def _match_id(db: Session, first_id: str, second_id: str) -> int | None:
    if not _has_match(db, first_id, second_id):
        return None
    user_a, user_b = sorted((first_id, second_id))
    match = db.scalar(
        select(FeedMatch).where(FeedMatch.user_a_id == user_a, FeedMatch.user_b_id == user_b)
    )
    if match is None:
        match = FeedMatch(user_a_id=user_a, user_b_id=user_b)
        db.add(match)
        db.flush()
    return match.id


def _filiere_name(value: str | None) -> str | None:
    if value is None:
        return None
    labels = {
        "flesh-anglais": "Anglais",
        "flesh-histoire": "Histoire",
        "flesh-geographie": "Géographie",
        "flesh-lettres-modernes": "Lettres modernes",
        "flesh-linguistique": "Linguistique",
        "fdsp-droit-public": "Droit public",
        "fdsp-droit-prive": "Droit privé",
        "fdsp-sciences-politiques": "Sciences politiques",
        "faseg-economie": "Économie",
        "faseg-gestion": "Gestion",
        "faseg-planification": "Planification",
        "fast-mathematiques": "Mathématiques",
        "fast-physique": "Sciences physiques",
        "fast-chimie": "Chimie",
        "fast-multimedia": "Métiers du multimédia et d’Internet",
        "fss-sante": "Sciences de la santé",
        "isma-agriculture": "Métiers de l’agriculture",
        "ispau-pedagogie": "Sciences pédagogiques",
    }
    return labels.get(value, value.replace("-", " ").title())


def _item_payload(
    db: Session,
    impression: FeedImpression,
    profile: User,
    media: list[Media],
    *,
    media_base_url: str,
    media_secret: str,
    super_liked_you: bool = False,
) -> dict[str, object]:
    media_payload = []
    now = utcnow()
    last_active_at = as_utc(profile.last_active_at) if profile.last_active_at else None
    for item in media:
        public_media_id = _media_id(db, item.id)
        token = _media_token(item, public_media_id, impression.viewer_id, media_secret, now)
        media_payload.append(
            {
                "id": public_media_id,
                "kind": item.kind,
                "url": (f"{media_base_url.rstrip('/')}/feed/media/{public_media_id}?token={token}"),
                "thumbnail_url": None,
                "duration_ms": None,
            }
        )
    return {
        "impression_id": impression.id,
        "super_liked_you": super_liked_you,
        "profile": {
            "id": _profile_id(db, profile.id),
            "first_name": profile.first_name or "",
            "age": profile.age,
            "bio": profile.bio or "",
            "filiere": (
                {"id": profile.filiere, "name": _filiere_name(profile.filiere)}
                if profile.filiere
                else None
            ),
            "interests": [
                {"id": interest, "label": interest.replace("-", " ").title()}
                for interest in profile.interests
            ],
            "verified": profile.verification_status == "approved",
            "is_online": (
                last_active_at is not None
                and timedelta(0) <= now - last_active_at <= _ONLINE_WINDOW,
            ),
            "last_active_at": last_active_at.isoformat() if last_active_at else None,
            "badge": (
                {"kind": "verified", "label": "Profil vérifié"}
                if profile.verification_status == "approved"
                else None
            ),
            "media": media_payload,
        },
    }


def build_feed(
    db: Session, viewer: User, size: int, media_base_url: str, media_secret: str
) -> dict[str, object]:
    now = utcnow()
    request_id = str(uuid.uuid4())
    preference = _get_preference(db, viewer.id)
    items: list[dict[str, object]] = []

    if viewer.profile_complete and viewer.gender in {"M", "F"} and viewer.age is not None:
        opposite = "F" if viewer.gender == "M" else "M"
        candidates = list(
            db.scalars(
                select(User)
                .where(
                    User.profile_complete.is_(True),
                    User.gender == opposite,
                    User.age.is_not(None),
                    User.age >= preference.age_min,
                    User.age <= preference.age_max,
                    User.id != viewer.id,
                )
                .order_by(User.created_at, User.id)
            )
        )
        if candidates:
            candidate_ids = [candidate.id for candidate in candidates]
            all_media = list(db.scalars(select(Media).where(Media.user_id.in_(candidate_ids))))
            media_by_user: dict[str, list[Media]] = {}
            for media in all_media:
                media_by_user.setdefault(media.user_id, []).append(media)
            for rows in media_by_user.values():
                rows.sort(key=lambda media: (media.kind != "video", media.created_at, media.id))

            candidate_preferences = {
                item.user_id: item
                for item in db.scalars(
                    select(FeedPreference).where(FeedPreference.user_id.in_(candidate_ids))
                )
            }
            block_rows = db.execute(
                select(FeedBlock.blocker_id, FeedBlock.blocked_id).where(
                    or_(FeedBlock.blocker_id == viewer.id, FeedBlock.blocked_id == viewer.id)
                )
            ).all()
            blocked = {
                uid
                for blocker, blocked_id in block_rows
                for uid in (blocker, blocked_id)
                if uid != viewer.id
            }

            histories: dict[str, list[FeedImpression]] = {}
            for impression in db.scalars(
                select(FeedImpression)
                .where(FeedImpression.viewer_id == viewer.id)
                .order_by(FeedImpression.shown_at, FeedImpression.id)
            ):
                histories.setdefault(impression.shown_user_id, []).append(impression)

            pair_decisions: dict[tuple[str, str], FeedImpression] = {}
            for impression in db.scalars(
                select(FeedImpression)
                .where(FeedImpression.decided_at.is_not(None))
                .order_by(FeedImpression.decided_at, FeedImpression.id)
            ):
                pair_decisions[(impression.viewer_id, impression.shown_user_id)] = impression

            viewer_verified = viewer.verification_status == "approved"
            available: list[tuple[User, list[Media], bool, bool]] = []
            for candidate in candidates:
                media = media_by_user.get(candidate.id, [])
                if not media or candidate.id in blocked:
                    continue
                if preference.only_verified and candidate.verification_status != "approved":
                    continue
                if preference.filieres and candidate.filiere not in preference.filieres:
                    continue
                candidate_pref = candidate_preferences.get(candidate.id)
                if candidate_pref is not None:
                    if not candidate_pref.age_min <= viewer.age <= candidate_pref.age_max:
                        continue
                    if candidate_pref.only_verified and not viewer_verified:
                        continue
                    if candidate_pref.filieres and viewer.filiere not in candidate_pref.filieres:
                        continue

                history = histories.get(candidate.id, [])
                if any(
                    not row.decision and now - as_utc(row.shown_at) < _IN_FLIGHT for row in history
                ):
                    continue
                latest = next(
                    (row for row in reversed(history) if row.decided_at is not None), None
                )
                if latest is not None:
                    if latest.decision in {"like", "super_like"}:
                        continue
                    appearances = len(history)
                    if appearances >= _MAX_APPEARANCES:
                        continue
                    gap = timedelta(days=_RESURFACE_DAYS * 2 ** (appearances - 1))
                    if now - as_utc(latest.decided_at) < gap:  # type: ignore[arg-type]
                        continue

                incoming = pair_decisions.get((candidate.id, viewer.id))
                super_liked_you = incoming is not None and incoming.decision == "super_like"
                boosted = (
                    db.scalar(
                        select(FeedBoost.id)
                        .where(
                            FeedBoost.user_id == candidate.id,
                            FeedBoost.started_at <= now,
                            FeedBoost.ends_at > now,
                        )
                        .limit(1)
                    )
                    is not None
                )
                available.append((candidate, media, super_liked_you, boosted))

            random.shuffle(available)
            available.sort(key=lambda entry: (not entry[2], not entry[3]))
            for position, (candidate, media, super_liked_you, _) in enumerate(available[:size]):
                impression = FeedImpression(
                    request_id=request_id,
                    viewer_id=viewer.id,
                    shown_user_id=candidate.id,
                    media_id=media[0].id,
                    position=position,
                    shown_at=now,
                )
                db.add(impression)
                db.flush()
                items.append(
                    _item_payload(
                        db,
                        impression,
                        candidate,
                        media,
                        media_base_url=media_base_url,
                        media_secret=media_secret,
                        super_liked_you=super_liked_you,
                    )
                )

    _server_event(
        db,
        viewer,
        "feed_request",
        now,
        request_id=request_id,
        payload={"size": len(items)},
    )
    db.commit()
    return {"request_id": request_id, "items": items}


def record_swipe(
    db: Session, viewer: User, impression_id: int, decision: str, dwell_ms: int | None
) -> dict[str, object]:
    now = utcnow()
    impression = db.scalar(
        select(FeedImpression).where(
            FeedImpression.id == impression_id,
            FeedImpression.viewer_id == viewer.id,
        )
    )
    if impression is None:
        raise AppError("impression_not_found", "Profil introuvable.", 404)
    if impression.decision:
        if impression.decision != decision:
            raise AppError("already_decided", "Ce profil a déjà reçu une autre décision.", 409)
        match_id = _match_id(db, viewer.id, impression.shown_user_id)
        db.commit()
        return {"matched": match_id is not None, "match_id": match_id}

    if decision == "super_like":
        previous = db.scalar(
            select(FeedImpression.id).where(
                FeedImpression.viewer_id == viewer.id,
                FeedImpression.shown_user_id == impression.shown_user_id,
                FeedImpression.decision == "super_like",
                FeedImpression.decided_at.is_not(None),
            )
        )
        if previous is not None:
            raise AppError(
                "already_super_liked", "Vous avez déjà envoyé un super like à cette personne.", 409
            )
        entitlements = entitlements_for(db, viewer, now)
        if entitlements["super_likes"]["remaining"] <= 0:  # type: ignore[index]
            raise AppError(
                "entitlement_required", "Vous avez utilisé tous vos super likes du jour.", 403
            )

    impression.decision = decision
    impression.decided_at = now
    impression.dwell_ms = dwell_ms
    match_id = (
        _match_id(db, viewer.id, impression.shown_user_id)
        if decision in {"like", "super_like"}
        else None
    )
    _server_event(
        db,
        viewer,
        "swipe",
        now,
        request_id=impression.request_id,
        subject_id=_profile_id(db, impression.shown_user_id),
        payload={
            "decision": decision,
            "impression_id": impression.id,
            "dwell_ms": dwell_ms,
            "matched": match_id is not None,
        },
    )
    db.commit()
    return {"matched": match_id is not None, "match_id": match_id}


def _item_for_impression(
    db: Session, impression: FeedImpression, media_base_url: str, media_secret: str
) -> dict[str, object]:
    profile = db.get(User, impression.shown_user_id)
    if profile is None:
        raise AppError("profile_unavailable", "Ce profil n'est plus disponible.", 409)
    media = list(
        db.scalars(
            select(Media)
            .where(Media.user_id == profile.id)
            .order_by(Media.kind.desc(), Media.created_at, Media.id)
        )
    )
    if not media:
        raise AppError("profile_unavailable", "Ce profil n'a plus de média disponible.", 409)
    return {
        "item": _item_payload(
            db,
            impression,
            profile,
            media,
            media_base_url=media_base_url,
            media_secret=media_secret,
            super_liked_you=_current_decision(db, profile.id, impression.viewer_id) == "super_like",
        )
    }


def rewind(db: Session, viewer: User, media_base_url: str, media_secret: str) -> dict[str, object]:
    now = utcnow()
    quotas = entitlements_for(db, viewer, now)["rewind"]
    if not quotas["allowed"]:  # type: ignore[index]
        raise AppError("entitlement_required", "Vous avez utilisé votre retour du jour.", 403)
    impression = db.scalar(
        select(FeedImpression)
        .where(
            FeedImpression.viewer_id == viewer.id,
            FeedImpression.decided_at.is_not(None),
        )
        .order_by(FeedImpression.decided_at.desc(), FeedImpression.id.desc())
        .limit(1)
    )
    if impression is None or now - as_utc(impression.decided_at) > _REWIND_WINDOW:  # type: ignore[arg-type]
        raise AppError("nothing_to_rewind", "Rien à annuler.", 409)
    if impression.decision in {"like", "super_like"} and _has_match(
        db, viewer.id, impression.shown_user_id
    ):
        raise AppError("cannot_rewind_match", "Ce like a déjà donné un match.", 409)

    undone = impression.decision
    impression.decision = ""
    impression.decided_at = None
    impression.dwell_ms = None
    db.add(FeedAction(user_id=viewer.id, kind="rewind", created_at=now))
    _server_event(
        db,
        viewer,
        "rewind",
        now,
        request_id=impression.request_id,
        subject_id=_profile_id(db, impression.shown_user_id),
        payload={"impression_id": impression.id, "undone": undone},
    )
    db.flush()
    result = _item_for_impression(db, impression, media_base_url, media_secret)
    db.commit()
    return result


def activate_boost(db: Session, user: User) -> datetime:
    now = utcnow()
    active = db.scalar(
        select(FeedBoost.id).where(
            FeedBoost.user_id == user.id,
            FeedBoost.started_at <= now,
            FeedBoost.ends_at > now,
        )
    )
    if active is not None:
        raise AppError("boost_active", "Un boost est déjà en cours.", 409)
    used = _count(
        db, FeedBoost, FeedBoost.user_id == user.id, FeedBoost.started_at >= _month_start(now)
    )
    if used >= _BOOSTS_PER_MONTH:
        raise AppError("entitlement_required", "Vous avez utilisé votre boost du mois.", 403)
    ends_at = now + timedelta(minutes=_BOOST_MINUTES)
    db.add(FeedBoost(user_id=user.id, started_at=now, ends_at=ends_at))
    _server_event(db, user, "boost", now, payload={"minutes": _BOOST_MINUTES})
    db.commit()
    return ends_at


def _target_user(db: Session, public_id: int) -> User:
    identity = db.get(FeedProfileId, public_id)
    user = db.get(User, identity.user_id) if identity else None
    if user is None:
        raise AppError("user_not_found", "Profil introuvable.", 404)
    return user


def block_user(db: Session, blocker: User, public_id: int) -> None:
    target = _target_user(db, public_id)
    if target.id == blocker.id:
        raise AppError("invalid_target", "Vous ne pouvez pas vous bloquer vous-même.", 422)
    existing = db.scalar(
        select(FeedBlock.id).where(
            FeedBlock.blocker_id == blocker.id, FeedBlock.blocked_id == target.id
        )
    )
    if existing is None:
        db.add(FeedBlock(blocker_id=blocker.id, blocked_id=target.id))
        db.commit()


def report_user(db: Session, reporter: User, public_id: int, reason: str, details: str) -> None:
    target = _target_user(db, public_id)
    if target.id == reporter.id:
        raise AppError("invalid_target", "Vous ne pouvez pas vous signaler vous-même.", 422)
    db.add(
        FeedReport(
            reporter_id=reporter.id,
            reported_id=target.id,
            reason=reason,
            details=details,
        )
    )
    db.commit()


def feed_media(db: Session, public_id: int, token: str, secret: str) -> Media:
    identity = db.get(FeedMediaId, public_id)
    media = db.get(Media, identity.media_id) if identity else None
    if media is None:
        raise AppError("not_found", "Fichier introuvable.", 404)
    claims = _read_media_token(token, secret, utcnow())
    if (
        claims is None
        or claims.get("profile_id") != public_id
        or claims.get("media_id") != media.id
        or not isinstance(claims.get("viewer_id"), str)
    ):
        raise AppError("not_found", "Fichier introuvable.", 404)
    shown = db.scalar(
        select(FeedImpression.id).where(
            FeedImpression.viewer_id == claims["viewer_id"],
            FeedImpression.shown_user_id == media.user_id,
        )
    )
    if shown is None:
        raise AppError("not_found", "Fichier introuvable.", 404)
    if not Path(media.path).is_file():
        raise AppError("not_found", "Fichier introuvable.", 404)
    return media


def ingest_events(db: Session, user: User, raw_events: object) -> dict[str, object]:
    if not isinstance(raw_events, list):
        raise AppError("validation_error", "events doit être une liste.", 422)
    if len(raw_events) > 100:
        raise AppError("batch_too_large", "100 événements au maximum par paquet.", 413)

    now = utcnow()
    accepted: list[dict[str, object]] = []
    rejected: list[dict[str, object]] = []
    seen: set[str] = set()
    for index, event in enumerate(raw_events):
        code = None
        if not isinstance(event, dict):
            code = "not_an_object"
        else:
            try:
                event_id = str(uuid.UUID(event.get("event_id", "")))
            except (ValueError, TypeError, AttributeError):
                code = "bad_event_id"
            kind = event.get("type")
            if code is None and not isinstance(kind, str):
                code = "unknown_type"
            elif code is None and kind in {"feed_request", "swipe", "rewind", "boost"}:
                code = "server_only"
            elif code is None and kind not in _CLIENT_EVENTS:
                code = "unknown_type"

            occurred_at = None
            if code is None:
                value = event.get("occurred_at")
                if isinstance(value, str):
                    with suppress(ValueError):
                        occurred_at = datetime.fromisoformat(value.replace("Z", "+00:00"))
                if occurred_at is None or occurred_at.tzinfo is None:
                    code = "bad_timestamp"
                else:
                    occurred_at = occurred_at.astimezone(UTC)
                    if now - occurred_at > timedelta(days=7):
                        code = "too_old"
                    elif occurred_at - now > timedelta(minutes=5):
                        occurred_at = now

            payload = event.get("payload", {}) if isinstance(event, dict) else {}
            if code is None and (
                not isinstance(payload, dict) or len(json.dumps(payload, default=str)) > 2048
            ):
                code = "bad_payload"
            clean_payload: dict[str, int] = {}
            if code is None:
                for key, (minimum, maximum) in _CLIENT_EVENTS[kind].items():
                    if key not in payload:
                        continue
                    value = payload[key]
                    if (
                        isinstance(value, bool)
                        or not isinstance(value, int)
                        or not minimum <= value <= maximum
                    ):
                        code = "bad_payload"
                        break
                    clean_payload[key] = value
                if (
                    code is None
                    and kind in _REQUIRED_EVENT_FIELDS
                    and "media_id" not in clean_payload
                ):
                    code = "bad_payload"

            request_id = None
            if code is None and event.get("request_id") is not None:
                try:
                    request_id = str(uuid.UUID(event["request_id"]))
                except (ValueError, TypeError, AttributeError):
                    code = "bad_request_id"
            subject_id = event.get("subject_id")
            if (
                code is None
                and subject_id is not None
                and (
                    isinstance(subject_id, bool)
                    or not isinstance(subject_id, int)
                    or subject_id < 1
                )
            ):
                code = "bad_subject"
            if code is None and event_id in seen:
                code = "duplicate_in_batch"
            if code is None:
                seen.add(event_id)
                accepted.append(
                    {
                        "event_id": event_id,
                        "type": kind,
                        "occurred_at": occurred_at,
                        "request_id": request_id,
                        "subject_id": subject_id,
                        "payload": clean_payload,
                    }
                )
        if code is not None:
            rejected.append({"index": index, "code": code})

    incoming_ids = [str(event["event_id"]) for event in accepted]
    existing = (
        set(db.scalars(select(FeedEvent.event_id).where(FeedEvent.event_id.in_(incoming_ids))))
        if incoming_ids
        else set()
    )
    fresh = [event for event in accepted if event["event_id"] not in existing]
    for event in fresh:
        db.add(
            FeedEvent(
                event_id=str(event["event_id"]),
                user_id=user.id,
                type=str(event["type"]),
                source="app",
                occurred_at=event["occurred_at"],
                received_at=now,
                request_id=event["request_id"],
                subject_id=event["subject_id"],
                payload_json=json.dumps(event["payload"]),
            )
        )
    db.commit()
    return {
        "accepted": len(fresh),
        "duplicates": len(accepted) - len(fresh),
        "rejected": rejected,
    }
