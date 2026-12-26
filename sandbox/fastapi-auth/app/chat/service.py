"""Règles de la messagerie : qui peut écrire, délai de 24 h pour le premier message, appels."""

import uuid
from datetime import datetime, timedelta
from pathlib import Path

import jwt
from sqlalchemy import or_, select
from sqlalchemy.orm import Session, sessionmaker

from app.chat import livekit
from app.chat.hub import Hub
from app.chat.models import ChatCall, ChatClear, ChatDevice, ChatFile, ChatMessage
from app.chat.push import PushSender
from app.config import Settings
from app.errors import AppError
from app.feed import service as feed
from app.feed.models import FeedBlock, FeedMatch, FeedProfileId
from app.profile.models import Media
from app.security import as_utc, utcnow
from app.users.models import User

# La fille a 24 h après le match pour écrire. Passé ce délai, la discussion disparaît.
FIRST_MESSAGE_WINDOW = timedelta(hours=24)
RING_SECONDS = 45
MAX_FILE_BYTES = 12 * 1024 * 1024
KINDS = {"text", "voice", "sticker", "gif", "image"}
_FILE_TYPES = {
    "image/jpeg": "jpg",
    "image/png": "png",
    "image/webp": "webp",
    "audio/mp4": "m4a",
    "audio/aac": "aac",
    "audio/mpeg": "mp3",
    "audio/ogg": "ogg",
}


_EXTENSION_TYPES = {
    "jpg": "image/jpeg",
    "jpeg": "image/jpeg",
    "png": "image/png",
    "webp": "image/webp",
    "m4a": "audio/mp4",
    "aac": "audio/aac",
    "mp3": "audio/mpeg",
    "ogg": "audio/ogg",
}


def resolve_content_type(filename: str | None, declared: str | None) -> str:
    """Le type annoncé s'il est connu, sinon celui de l'extension."""
    if declared in _FILE_TYPES:
        return declared  # type: ignore[return-value]
    extension = (filename or "").rsplit(".", 1)[-1].lower()
    return _EXTENSION_TYPES.get(extension, declared or "")


def _not_found() -> AppError:
    return AppError("conversation_not_found", "Discussion introuvable.", 404)


def _blocked(db: Session, first: str, second: str) -> bool:
    return (
        db.scalar(
            select(FeedBlock.id).where(
                or_(
                    (FeedBlock.blocker_id == first) & (FeedBlock.blocked_id == second),
                    (FeedBlock.blocker_id == second) & (FeedBlock.blocked_id == first),
                )
            )
        )
        is not None
    )


def _partner_of(match: FeedMatch, user_id: str) -> str:
    return match.user_b_id if match.user_a_id == user_id else match.user_a_id


def _participant(db: Session, user: User, match_id: int) -> tuple[FeedMatch, User]:
    match = db.get(FeedMatch, match_id)
    if match is None or user.id not in (match.user_a_id, match.user_b_id):
        raise _not_found()
    partner = db.get(User, _partner_of(match, user.id))
    if partner is None or _blocked(db, user.id, partner.id):
        raise _not_found()
    return match, partner


def _has_messages(db: Session, match_id: int) -> bool:
    return (
        db.scalar(select(ChatMessage.id).where(ChatMessage.match_id == match_id).limit(1))
        is not None
    )


def _deadline(match: FeedMatch) -> datetime:
    return as_utc(match.created_at) + FIRST_MESSAGE_WINDOW


def _expired(db: Session, match: FeedMatch, now: datetime) -> bool:
    return not _has_messages(db, match.id) and now > _deadline(match)


def _cleared_before(db: Session, match_id: int, user_id: str) -> int:
    clear = db.scalar(
        select(ChatClear).where(ChatClear.match_id == match_id, ChatClear.user_id == user_id)
    )
    return clear.cleared_before_id if clear else 0


def message_payload(message: ChatMessage, viewer_id: str) -> dict[str, object]:
    status = "read" if message.read_at else "delivered" if message.delivered_at else "sent"
    return {
        "id": message.id,
        "conversation_id": message.match_id,
        "from_me": message.sender_id == viewer_id,
        "kind": message.kind,
        "text": message.text,
        "media_url": message.media_url,
        "duration_ms": message.duration_ms,
        "created_at": as_utc(message.created_at).isoformat(),
        "status": status,
        "client_id": message.client_id,
    }


def _avatar_url(db: Session, partner: User, viewer: User, base_url: str, secret: str) -> str | None:
    """Lien signé vers la première photo d'une personne : la mienne ou celle d'un match."""
    media = db.scalar(
        select(Media)
        .where(Media.user_id == partner.id, Media.kind == "photo")
        .order_by(Media.created_at)
    )
    if media is None:
        return None
    expires = int((utcnow() + timedelta(hours=6)).timestamp())
    token = jwt.encode(
        {"typ": "chatavatar", "mid": media.id, "viewer": viewer.id, "exp": expires},
        secret,
        algorithm="HS256",
    )
    return f"{base_url.rstrip('/')}/chat/avatar/{media.id}?token={token}"


def read_avatar(db: Session, media_id: str, token: str, secret: str) -> Media:
    try:
        claims = jwt.decode(token, secret, algorithms=["HS256"])
    except jwt.PyJWTError:
        raise AppError("not_found", "Photo introuvable.", 404) from None
    media = db.get(Media, media_id)
    if claims.get("typ") != "chatavatar" or claims.get("mid") != media_id or media is None:
        raise AppError("not_found", "Photo introuvable.", 404)
    if not Path(media.path).is_file():
        raise AppError("not_found", "Photo introuvable.", 404)
    return media


def _partner_payload(
    db: Session, hub: Hub, partner: User, viewer: User, base_url: str, secret: str
) -> dict[str, object]:
    now = utcnow()
    last = as_utc(partner.last_active_at) if partner.last_active_at else None
    recently = last is not None and timedelta(0) <= now - last <= feed._ONLINE_WINDOW
    return {
        "id": feed._profile_id(db, partner.id),
        "first_name": partner.first_name or "",
        "age": partner.age,
        "avatar_url": _avatar_url(db, partner, viewer, base_url, secret),
        "is_online": hub.is_online(partner.id) or recently,
        "last_active_at": last.isoformat() if last else None,
    }


def my_profile(db: Session, user: User, base_url: str, secret: str) -> dict[str, object]:
    """Ma photo et mon prénom, pour l'écran du match (la photo envoyée à l'inscription)."""
    payload = {
        "id": feed._profile_id(db, user.id),
        "first_name": user.first_name or "",
        "avatar_url": _avatar_url(db, user, user, base_url, secret),
    }
    db.commit()
    return payload


def conversations(
    db: Session, hub: Hub, user: User, base_url: str, secret: str
) -> list[dict[str, object]]:
    now = utcnow()
    matches = db.scalars(
        select(FeedMatch).where(or_(FeedMatch.user_a_id == user.id, FeedMatch.user_b_id == user.id))
    ).all()
    out: list[dict[str, object]] = []
    for match in matches:
        partner = db.get(User, _partner_of(match, user.id))
        if partner is None or _blocked(db, user.id, partner.id) or _expired(db, match, now):
            continue
        floor = _cleared_before(db, match.id, user.id)
        last = db.scalar(
            select(ChatMessage)
            .where(ChatMessage.match_id == match.id, ChatMessage.id > floor)
            .order_by(ChatMessage.id.desc())
            .limit(1)
        )
        unread = len(
            db.scalars(
                select(ChatMessage.id).where(
                    ChatMessage.match_id == match.id,
                    ChatMessage.sender_id != user.id,
                    ChatMessage.read_at.is_(None),
                    ChatMessage.id > floor,
                )
            ).all()
        )
        started = _has_messages(db, match.id)
        out.append(
            {
                "id": match.id,
                "partner": _partner_payload(db, hub, partner, user, base_url, secret),
                "matched_at": as_utc(match.created_at).isoformat(),
                "first_message_deadline": _deadline(match).isoformat(),
                "started": started,
                "can_write": started or user.gender == "F",
                "last_message": message_payload(last, user.id) if last else None,
                "unread": unread,
            }
        )
    db.commit()
    out.sort(
        key=lambda c: (c["last_message"] or {}).get("created_at") or str(c["matched_at"]),  # type: ignore[union-attr]
        reverse=True,
    )
    return out


def list_messages(
    db: Session, user: User, match_id: int, before: int | None, limit: int
) -> list[dict[str, object]]:
    match, _ = _participant(db, user, match_id)
    floor = _cleared_before(db, match.id, user.id)
    query = select(ChatMessage).where(ChatMessage.match_id == match.id, ChatMessage.id > floor)
    if before is not None:
        query = query.where(ChatMessage.id < before)
    rows = db.scalars(query.order_by(ChatMessage.id.desc()).limit(limit)).all()
    return [message_payload(m, user.id) for m in reversed(rows)]


def send_message(
    db: Session,
    hub: Hub,
    push: PushSender,
    sender: User,
    match_id: int,
    *,
    kind: str,
    text: str | None,
    media_url: str | None,
    duration_ms: int | None,
    client_id: str | None,
) -> dict[str, object]:
    match, partner = _participant(db, sender, match_id)
    if client_id:
        existing = db.scalar(
            select(ChatMessage).where(
                ChatMessage.match_id == match.id,
                ChatMessage.sender_id == sender.id,
                ChatMessage.client_id == client_id,
            )
        )
        if existing is not None:
            return message_payload(existing, sender.id)

    now = utcnow()
    if not _has_messages(db, match.id):
        if sender.gender != "F":
            raise AppError("girl_must_start", "C'est à elle d'écrire en premier.", 403)
        if now > _deadline(match):
            raise AppError("conversation_expired", "Cette discussion a expiré.", 410)

    message = ChatMessage(
        match_id=match.id,
        sender_id=sender.id,
        client_id=client_id,
        kind=kind,
        text=text,
        media_url=media_url,
        duration_ms=duration_ms,
        created_at=now,
        delivered_at=now if hub.is_online(partner.id) else None,
    )
    db.add(message)
    db.commit()

    hub.publish(
        partner.id, {"type": "message.new", "message": message_payload(message, partner.id)}
    )
    if not hub.is_online(partner.id):
        _push(
            db,
            push,
            partner.id,
            sender.first_name or "Loveline",
            _preview(message),
            {"type": "message", "conversation_id": str(match.id)},
        )
    return message_payload(message, sender.id)


def _preview(message: ChatMessage) -> str:
    return {
        "text": message.text or "",
        "voice": "Message vocal",
        "sticker": "Sticker",
        "gif": "GIF",
        "image": "Photo",
    }[message.kind]


def _push(
    db: Session, push: PushSender, user_id: str, title: str, body: str, data: dict[str, str]
) -> None:
    tokens = list(db.scalars(select(ChatDevice.token).where(ChatDevice.user_id == user_id)).all())
    if tokens:
        push.send(tokens, title, body, data)


def mark_read(db: Session, hub: Hub, user: User, match_id: int) -> int:
    match, partner = _participant(db, user, match_id)
    now = utcnow()
    rows = db.scalars(
        select(ChatMessage).where(
            ChatMessage.match_id == match.id,
            ChatMessage.sender_id == partner.id,
            ChatMessage.read_at.is_(None),
        )
    ).all()
    for row in rows:
        row.read_at = now
        row.delivered_at = row.delivered_at or now
    db.commit()
    if rows:
        hub.publish(
            partner.id,
            {
                "type": "message.status",
                "conversation_id": match.id,
                "up_to": max(r.id for r in rows),
                "status": "read",
            },
        )
    return len(rows)


def clear(db: Session, user: User, match_id: int) -> None:
    match, _ = _participant(db, user, match_id)
    last_id = (
        db.scalar(
            select(ChatMessage.id)
            .where(ChatMessage.match_id == match.id)
            .order_by(ChatMessage.id.desc())
            .limit(1)
        )
        or 0
    )
    clear_row = db.scalar(
        select(ChatClear).where(ChatClear.match_id == match.id, ChatClear.user_id == user.id)
    )
    if clear_row is None:
        db.add(ChatClear(match_id=match.id, user_id=user.id, cleared_before_id=last_id))
    else:
        clear_row.cleared_before_id = last_id
    db.commit()


def add_file(
    db: Session, settings: Settings, user: User, match_id: int, *, content_type: str, data: bytes
) -> ChatFile:
    match, _ = _participant(db, user, match_id)
    extension = _FILE_TYPES.get(content_type)
    if extension is None:
        raise AppError("unsupported_file", "Format de fichier non accepté.", 415)
    if len(data) > MAX_FILE_BYTES:
        raise AppError("file_too_large", "Fichier trop lourd (12 Mo au plus).", 413)
    folder = Path(settings.media_dir) / "chat"
    folder.mkdir(parents=True, exist_ok=True)
    file = ChatFile(
        match_id=match.id, owner_id=user.id, path="", content_type=content_type, size=len(data)
    )
    file.path = str(folder / f"{file.id}.{extension}")
    Path(file.path).write_bytes(data)
    db.add(file)
    db.commit()
    return file


def file_url(file: ChatFile, base_url: str, secret: str) -> str:
    now = utcnow()
    token = jwt.encode(
        {"fid": file.id, "typ": "chatmedia", "exp": int((now + timedelta(days=30)).timestamp())},
        secret,
        algorithm="HS256",
    )
    return f"{base_url.rstrip('/')}/chat/media/{file.id}?token={token}"


def read_file(db: Session, file_id: str, token: str, secret: str) -> ChatFile:
    try:
        claims = jwt.decode(token, secret, algorithms=["HS256"])
    except jwt.PyJWTError:
        raise AppError("not_found", "Fichier introuvable.", 404) from None
    file = db.get(ChatFile, file_id)
    if claims.get("typ") != "chatmedia" or claims.get("fid") != file_id or file is None:
        raise AppError("not_found", "Fichier introuvable.", 404)
    return file


def register_device(db: Session, user: User, token: str, platform: str) -> None:
    existing = db.scalar(select(ChatDevice).where(ChatDevice.token == token))
    if existing is None:
        db.add(ChatDevice(user_id=user.id, token=token, platform=platform))
    else:
        existing.user_id = user.id
    db.commit()


# --- Appels voix et vidéo (LiveKit) ----------------------------------------------------------


def _call_token(settings: Settings, user: User, call: ChatCall) -> str:
    return livekit.mint_token(
        settings, identity=user.id, name=user.first_name or "Loveline", room=call.room
    )


def _call_answer(settings: Settings, call: ChatCall, user: User) -> dict[str, object]:
    return {
        "call_id": call.id,
        "conversation_id": call.match_id,
        "kind": call.kind,
        "room": call.room,
        "livekit_url": settings.livekit_url,
        "token": _call_token(settings, user, call),
    }


def start_call(
    db: Session,
    settings: Settings,
    hub: Hub,
    push: PushSender,
    user: User,
    match_id: int,
    kind: str,
    base_url: str,
) -> dict[str, object]:
    match, partner = _participant(db, user, match_id)
    if not _has_messages(db, match.id):
        raise AppError("call_not_allowed", "Les appels s'ouvrent après le premier message.", 403)
    now = utcnow()
    recent = db.scalar(
        select(ChatCall).where(
            ChatCall.match_id == match.id,
            ChatCall.status == "ringing",
            ChatCall.created_at > now - timedelta(seconds=RING_SECONDS),
        )
    )
    if recent is not None:
        raise AppError("call_in_progress", "Un appel est déjà en cours.", 409)
    call = ChatCall(
        match_id=match.id,
        caller_id=user.id,
        callee_id=partner.id,
        kind=kind,
        room=f"call-{uuid.uuid4().hex[:16]}",
    )
    db.add(call)
    db.commit()
    invite = {
        "type": "call.invite",
        "call": {
            "id": call.id,
            "conversation_id": match.id,
            "kind": kind,
            "caller": _partner_payload(db, hub, user, partner, base_url, settings.jwt_secret),
        },
    }
    hub.publish(partner.id, invite)
    if not hub.is_online(partner.id):
        label = "Appel vidéo" if kind == "video" else "Appel vocal"
        _push(
            db,
            push,
            partner.id,
            user.first_name or "Loveline",
            label,
            {"type": "call", "call_id": call.id},
        )
    return _call_answer(settings, call, user)


def _get_call(db: Session, user: User, call_id: str) -> ChatCall:
    call = db.get(ChatCall, call_id)
    if call is None or user.id not in (call.caller_id, call.callee_id):
        raise AppError("call_not_found", "Appel introuvable.", 404)
    return call


def accept_call(
    db: Session, settings: Settings, hub: Hub, user: User, call_id: str
) -> dict[str, object]:
    call = _get_call(db, user, call_id)
    now = utcnow()
    if call.callee_id != user.id or call.status != "ringing":
        raise AppError("call_not_ringing", "Cet appel n'est plus en cours.", 409)
    if now - as_utc(call.created_at) > timedelta(seconds=RING_SECONDS):
        call.status = "missed"
        call.ended_at = now
        db.commit()
        raise AppError("call_missed", "Appel manqué.", 410)
    call.status = "accepted"
    call.answered_at = now
    db.commit()
    hub.publish(call.caller_id, {"type": "call.accepted", "call_id": call.id})
    return _call_answer(settings, call, user)


def decline_call(db: Session, hub: Hub, user: User, call_id: str) -> None:
    call = _get_call(db, user, call_id)
    if call.status == "ringing":
        call.status = "declined"
        call.ended_at = utcnow()
        db.commit()
        hub.publish(
            call.caller_id if user.id == call.callee_id else call.callee_id,
            {"type": "call.declined", "call_id": call.id},
        )


def end_call(db: Session, hub: Hub, user: User, call_id: str) -> None:
    call = _get_call(db, user, call_id)
    if call.status in {"ringing", "accepted"}:
        call.status = "ended" if call.status == "accepted" else "missed"
        call.ended_at = utcnow()
        db.commit()
        other = call.callee_id if user.id == call.caller_id else call.caller_id
        hub.publish(other, {"type": "call.ended", "call_id": call.id, "status": call.status})


# --- Temps réel ------------------------------------------------------------------------------


def partner_user_id(factory: sessionmaker[Session], user_id: str, match_id: int) -> str | None:
    with factory() as db:
        match = db.get(FeedMatch, match_id)
        if match is None or user_id not in (match.user_a_id, match.user_b_id):
            return None
        partner = _partner_of(match, user_id)
        return None if _blocked(db, user_id, partner) else partner


def presence_targets(factory: sessionmaker[Session], user_id: str) -> tuple[int | None, list[str]]:
    """Mon identifiant public et les comptes à prévenir quand je me connecte ou me déconnecte.

    Lecture seule : l'identifiant public se crée quand la liste des discussions est demandée,
    et se connecter ne doit pas écrire en base.
    """
    with factory() as db:
        matches = db.scalars(
            select(FeedMatch).where(
                or_(FeedMatch.user_a_id == user_id, FeedMatch.user_b_id == user_id)
            )
        ).all()
        partners = [
            p for p in (_partner_of(m, user_id) for m in matches) if not _blocked(db, user_id, p)
        ]
        identity = db.scalar(select(FeedProfileId).where(FeedProfileId.user_id == user_id))
        return (identity.id if identity else None), partners


def touch_last_active(factory: sessionmaker[Session], user_id: str) -> None:
    with factory() as db:
        user = db.get(User, user_id)
        if user is not None:
            user.last_active_at = utcnow()
            db.commit()
