from fastapi import APIRouter, Depends, File, Form, UploadFile
from fastapi.responses import FileResponse, Response
from sqlalchemy.orm import Session

from app.auth.dependencies import current_user, get_app_settings
from app.config import Settings
from app.database import get_db
from app.profile import rules, service
from app.profile.schemas import CompleteOut, DeferOut, DocumentOut, MediaOut, ProfileIn
from app.security import as_utc
from app.users.models import User
from app.users.schemas import UserOut

router = APIRouter(prefix="/me", tags=["profile"])


def _read(upload: UploadFile, limit: int) -> bytes:
    """Lit au plus `limit` octets plus un : assez pour savoir que c'est trop gros, sans
    charger un fichier énorme en mémoire."""
    return upload.file.read(limit + 1)


@router.patch("/profile", response_model=UserOut)
def update_profile(
    payload: ProfileIn,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> User:
    return service.update_profile(db, user, payload)


@router.post("/profile/complete", response_model=CompleteOut)
def complete_profile(
    user: User = Depends(current_user), db: Session = Depends(get_db)
) -> CompleteOut:
    service.complete_profile(db, user)
    return CompleteOut(profile_complete=True)


@router.post("/media", response_model=MediaOut, status_code=201)
def upload_media(
    kind: str = Form(...),
    file: UploadFile = File(...),
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_app_settings),
) -> MediaOut:
    limit = rules.MAX_VIDEO_BYTES if kind == "video" else rules.MAX_PHOTO_BYTES
    media = service.add_media(
        db, settings, user, kind=kind, filename=file.filename, data=_read(file, limit)
    )
    return MediaOut(id=media.id, kind=media.kind, url=f"/me/media/{media.id}")


@router.get("/media/{media_id}")
def read_media(
    media_id: str, user: User = Depends(current_user), db: Session = Depends(get_db)
) -> FileResponse:
    media = service.get_media(db, user, media_id)
    return FileResponse(media.path, media_type=media.content_type)


@router.delete("/media/{media_id}", status_code=204)
def delete_media(
    media_id: str, user: User = Depends(current_user), db: Session = Depends(get_db)
) -> Response:
    service.remove_media(db, user, media_id)
    return Response(status_code=204)


@router.post("/verification", response_model=DocumentOut, status_code=201)
def upload_document(
    doc_type: str = Form(...),
    file: UploadFile = File(...),
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_app_settings),
) -> DocumentOut:
    document = service.add_document(
        db,
        settings,
        user,
        doc_type=doc_type,
        filename=file.filename,
        data=_read(file, rules.MAX_DOCUMENT_BYTES),
    )
    return DocumentOut(id=document.id, doc_type=document.doc_type)


@router.delete("/verification/{document_id}", status_code=204)
def delete_document(
    document_id: str, user: User = Depends(current_user), db: Session = Depends(get_db)
) -> Response:
    service.remove_document(db, user, document_id)
    return Response(status_code=204)


@router.post("/verification/defer", response_model=DeferOut)
def defer_verification(
    user: User = Depends(current_user), db: Session = Depends(get_db)
) -> DeferOut:
    user = service.defer_verification(db, user)
    deadline = user.verification_deadline
    return DeferOut(
        verification_status=user.verification_status,
        deadline=as_utc(deadline).isoformat() if deadline else "",
    )
