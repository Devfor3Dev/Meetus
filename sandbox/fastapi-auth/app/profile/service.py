"""Profil, médias et vérification d'identité."""

import uuid
from datetime import timedelta
from pathlib import Path

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.config import Settings
from app.errors import AppError
from app.profile import catalog, mp4, rules
from app.profile.models import Media, VerificationDocument
from app.profile.schemas import ProfileIn
from app.security import utcnow
from app.users.models import User

_PHOTO_TYPES = {"image/jpeg", "image/png", "image/gif"}
_DOCUMENT_TYPES = {"image/jpeg", "image/png"}
_EXTENSION_FOR = {
    "image/jpeg": "jpg",
    "image/png": "png",
    "image/gif": "gif",
    "video/mp4": "mp4",
}


def sniff(data: bytes) -> str | None:
    """Type réel d'un fichier d'après ses premiers octets : l'extension et le type annoncé par
    le client ne prouvent rien."""
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if data[:6] in (b"GIF87a", b"GIF89a"):
        return "image/gif"
    if mp4.has_ftyp(data):
        return "video/mp4"
    return None


def _extension(filename: str | None) -> str:
    return (filename or "").rsplit(".", 1)[-1].lower() if "." in (filename or "") else ""


def _count(db: Session, model: type, user: User, **where: str) -> int:
    query = select(func.count()).select_from(model).where(model.user_id == user.id)  # type: ignore[attr-defined]
    for column, value in where.items():
        query = query.where(getattr(model, column) == value)
    return int(db.scalar(query) or 0)


def _store(settings: Settings, user: User, data: bytes, content_type: str) -> str:
    folder = Path(settings.media_dir) / user.id
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"{uuid.uuid4().hex}.{_EXTENSION_FOR[content_type]}"
    path.write_bytes(data)
    return str(path)


def _remove_file(path: str) -> None:
    Path(path).unlink(missing_ok=True)


# Profil


def update_profile(db: Session, user: User, payload: ProfileIn) -> User:
    changes = payload.model_dump(exclude_unset=True)
    for field, value in changes.items():
        if value is None:
            continue
        if field == "interests":
            user.interests = value
        else:
            setattr(user, field, value)
    db.commit()
    db.refresh(user)
    return user


def complete_profile(db: Session, user: User) -> User:
    missing = []
    if user.gender is None:
        missing.append("gender")
    if user.age is None:
        missing.append("age")
    if user.filiere is None:
        missing.append("filiere")
    if not catalog.MIN_INTERESTS <= len(user.interests) <= catalog.MAX_INTERESTS:
        missing.append("interests")
    if len((user.bio or "").strip()) < rules.MIN_BIO:
        missing.append("bio")
    if _count(db, Media, user, kind="video") < 1:
        missing.append("videos")
    if _count(db, Media, user, kind="photo") < 1:
        missing.append("photos")
    if _count(db, VerificationDocument, user) < 1 and user.verification_status != "deferred":
        missing.append("verification")
    if missing:
        raise AppError(
            "profile_incomplete", f"Il manque : {', '.join(missing)}.", 422
        )
    user.profile_complete = True
    db.commit()
    db.refresh(user)
    return user


# Médias


def add_media(
    db: Session,
    settings: Settings,
    user: User,
    *,
    kind: str,
    filename: str | None,
    data: bytes,
) -> Media:
    if kind not in {"video", "photo"}:
        raise AppError("validation_error", "Type de média inconnu.", 422)
    is_video = kind == "video"
    allowed_ext = rules.VIDEO_EXTENSIONS if is_video else rules.PHOTO_EXTENSIONS
    limit = rules.MAX_VIDEO_BYTES if is_video else rules.MAX_PHOTO_BYTES
    maximum = rules.MAX_VIDEOS if is_video else rules.MAX_PHOTOS

    if _count(db, Media, user, kind=kind) >= maximum:
        raise AppError("media_limit_reached", "Nombre maximum de fichiers atteint.", 409)
    if len(data) > limit:
        raise AppError("file_too_large", "Fichier trop lourd.", 413)

    content_type = sniff(data)
    valid_type = "video/mp4" if is_video else None
    if (
        _extension(filename) not in allowed_ext
        or content_type is None
        or (is_video and content_type != valid_type)
        or (not is_video and content_type not in _PHOTO_TYPES)
    ):
        raise AppError("unsupported_media", "Format de fichier refusé.", 415)

    if is_video:
        seconds = mp4.duration_seconds(data)
        if seconds is None:
            raise AppError("unsupported_media", "Vidéo illisible.", 415)
        if seconds > rules.MAX_VIDEO_SECONDS:
            raise AppError("video_too_long", "Vidéo trop longue.", 422)

    media = Media(
        user_id=user.id,
        kind=kind,
        path=_store(settings, user, data, content_type),
        content_type=content_type,
        size=len(data),
    )
    db.add(media)
    db.commit()
    return media


def get_media(db: Session, user: User, media_id: str) -> Media:
    media = db.get(Media, media_id)
    if media is None or media.user_id != user.id:
        raise AppError("not_found", "Fichier introuvable.", 404)
    return media


def remove_media(db: Session, user: User, media_id: str) -> None:
    media = get_media(db, user, media_id)
    path = media.path
    db.delete(media)
    db.commit()
    _remove_file(path)


# Vérification d'identité


def add_document(
    db: Session,
    settings: Settings,
    user: User,
    *,
    doc_type: str,
    filename: str | None,
    data: bytes,
) -> VerificationDocument:
    if doc_type not in rules.DOC_TYPES:
        raise AppError("validation_error", "Type de document inconnu.", 422)
    if _count(db, VerificationDocument, user) >= rules.MAX_DOCUMENTS:
        raise AppError("media_limit_reached", "Nombre maximum de fichiers atteint.", 409)
    if len(data) > rules.MAX_DOCUMENT_BYTES:
        raise AppError("file_too_large", "Fichier trop lourd.", 413)

    content_type = sniff(data)
    if _extension(filename) not in rules.DOCUMENT_EXTENSIONS or content_type not in _DOCUMENT_TYPES:
        raise AppError("unsupported_media", "Format de fichier refusé.", 415)

    document = VerificationDocument(
        user_id=user.id,
        doc_type=doc_type,
        path=_store(settings, user, data, content_type),
        content_type=content_type,
        size=len(data),
    )
    db.add(document)
    if user.verification_status in {"none", "deferred", "rejected"}:
        user.verification_status = "pending"
        user.verification_deadline = None
    db.commit()
    return document


def remove_document(db: Session, user: User, document_id: str) -> None:
    document = db.get(VerificationDocument, document_id)
    if document is None or document.user_id != user.id:
        raise AppError("not_found", "Fichier introuvable.", 404)
    path = document.path
    db.delete(document)
    db.flush()
    if user.verification_status == "pending" and _count(db, VerificationDocument, user) == 0:
        user.verification_status = "none"
    db.commit()
    _remove_file(path)


def defer_verification(db: Session, user: User) -> User:
    """La personne reporte la vérification : un compte à rebours de sept jours démarre. Il ne
    repart pas de zéro si elle rappelle."""
    if user.verification_status in {"pending", "approved"}:
        return user
    user.verification_status = "deferred"
    if user.verification_deadline is None:
        user.verification_deadline = utcnow() + timedelta(days=rules.VERIFICATION_DEADLINE_DAYS)
    db.commit()
    db.refresh(user)
    return user
