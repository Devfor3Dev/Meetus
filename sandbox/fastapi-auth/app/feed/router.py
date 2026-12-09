from fastapi import APIRouter, Depends, Path, Query, Request
from fastapi.responses import FileResponse
from sqlalchemy.orm import Session

from app.auth.dependencies import current_user
from app.database import get_db
from app.profile.models import Media
from app.users.models import User

from . import service
from .schemas import PreferencesIn, ReportIn, SwipeIn, TargetIn

router = APIRouter(tags=["feed"])


@router.get("/feed/")
def get_feed(
    request: Request,
    size: int = Query(default=10, ge=1, le=20),
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    return service.build_feed(
        db,
        user,
        size,
        str(request.base_url),
        request.app.state.settings.jwt_secret,
    )


@router.get("/feed/preferences/")
def get_preferences(
    user: User = Depends(current_user), db: Session = Depends(get_db)
) -> dict[str, object]:
    return service.get_preferences(db, user)


@router.put("/feed/preferences/")
def update_preferences(
    payload: PreferencesIn,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    return service.update_preferences(db, user, payload.model_dump(exclude_unset=True))


@router.get("/feed/entitlements/")
def get_entitlements(
    user: User = Depends(current_user), db: Session = Depends(get_db)
) -> dict[str, object]:
    return service.entitlements_for(db, user)


@router.post("/feed/swipes/")
def swipe(
    payload: SwipeIn,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    return service.record_swipe(db, user, payload.impression_id, payload.decision, payload.dwell_ms)


@router.post("/feed/rewind/")
def rewind(
    request: Request, user: User = Depends(current_user), db: Session = Depends(get_db)
) -> dict[str, object]:
    return service.rewind(
        db,
        user,
        str(request.base_url),
        request.app.state.settings.jwt_secret,
    )


@router.post("/feed/boost/", status_code=201)
def boost(user: User = Depends(current_user), db: Session = Depends(get_db)) -> dict[str, str]:
    return {"active_until": service.activate_boost(db, user).isoformat()}


@router.post("/feed/block/")
def block(
    payload: TargetIn,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, bool]:
    service.block_user(db, user, payload.user_id)
    return {"blocked": True}


@router.post("/feed/report/", status_code=201)
def report(
    payload: ReportIn,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, bool]:
    service.report_user(db, user, payload.user_id, payload.reason, payload.details)
    return {"reported": True}


@router.get("/feed/media/{media_id}")
def read_feed_media(
    request: Request,
    media_id: int = Path(ge=1),
    token: str = Query(min_length=10),
    db: Session = Depends(get_db),
) -> FileResponse:
    media: Media = service.feed_media(db, media_id, token, request.app.state.settings.jwt_secret)
    return FileResponse(media.path, media_type=media.content_type)


@router.post("/events/")
def ingest_events(
    payload: dict[str, object],
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    return service.ingest_events(db, user, payload.get("events"))
