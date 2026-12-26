import anyio
from fastapi import (
    APIRouter,
    Depends,
    File,
    Query,
    Request,
    UploadFile,
    WebSocket,
    WebSocketDisconnect,
)
from fastapi.responses import FileResponse, Response
from sqlalchemy.orm import Session

from app.auth.dependencies import current_user
from app.chat import service
from app.chat.hub import Hub
from app.chat.push import PushSender
from app.chat.schemas import CallIn, DeviceIn, SendIn
from app.database import get_db
from app.errors import AppError
from app.security import decode_access_token, utcnow
from app.users.models import User

router = APIRouter(prefix="/chat", tags=["chat"])


def _hub(request: Request) -> Hub:
    return request.app.state.hub  # type: ignore[no-any-return]


def _push(request: Request) -> PushSender:
    return request.app.state.push  # type: ignore[no-any-return]


@router.get("/me")
def me(
    request: Request, user: User = Depends(current_user), db: Session = Depends(get_db)
) -> dict[str, object]:
    return service.my_profile(
        db, user, str(request.base_url), request.app.state.settings.jwt_secret
    )


@router.get("/conversations")
def conversations(
    request: Request, user: User = Depends(current_user), db: Session = Depends(get_db)
) -> dict[str, object]:
    items = service.conversations(
        db, _hub(request), user, str(request.base_url), request.app.state.settings.jwt_secret
    )
    return {"items": items}


@router.get("/conversations/{match_id}/messages")
def messages(
    match_id: int,
    before: int | None = Query(default=None, ge=1),
    limit: int = Query(default=50, ge=1, le=100),
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    return {"items": service.list_messages(db, user, match_id, before, limit)}


@router.post("/conversations/{match_id}/messages", status_code=201)
def send(
    match_id: int,
    payload: SendIn,
    request: Request,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    return service.send_message(
        db,
        _hub(request),
        _push(request),
        user,
        match_id,
        kind=payload.kind,
        text=payload.text,
        media_url=payload.media_url,
        duration_ms=payload.duration_ms,
        client_id=payload.client_id,
    )


@router.post("/conversations/{match_id}/read")
def read(
    match_id: int,
    request: Request,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, int]:
    return {"read": service.mark_read(db, _hub(request), user, match_id)}


@router.delete("/conversations/{match_id}/messages", status_code=204)
def clear(
    match_id: int, user: User = Depends(current_user), db: Session = Depends(get_db)
) -> Response:
    service.clear(db, user, match_id)
    return Response(status_code=204)


@router.post("/conversations/{match_id}/files", status_code=201)
def upload(
    match_id: int,
    request: Request,
    file: UploadFile = File(...),
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, str]:
    settings = request.app.state.settings
    data = file.file.read(service.MAX_FILE_BYTES + 1)
    stored = service.add_file(
        db,
        settings,
        user,
        match_id,
        content_type=service.resolve_content_type(file.filename, file.content_type),
        data=data,
    )
    return {
        "id": stored.id,
        "url": service.file_url(stored, str(request.base_url), settings.jwt_secret),
    }


@router.get("/avatar/{media_id}")
def avatar(
    media_id: str,
    request: Request,
    token: str = Query(min_length=10),
    db: Session = Depends(get_db),
) -> FileResponse:
    media = service.read_avatar(db, media_id, token, request.app.state.settings.jwt_secret)
    return FileResponse(media.path, media_type=media.content_type)


@router.get("/media/{file_id}")
def media(
    file_id: str,
    request: Request,
    token: str = Query(min_length=10),
    db: Session = Depends(get_db),
) -> FileResponse:
    stored = service.read_file(db, file_id, token, request.app.state.settings.jwt_secret)
    return FileResponse(stored.path, media_type=stored.content_type)


@router.post("/devices", status_code=204)
def device(
    payload: DeviceIn, user: User = Depends(current_user), db: Session = Depends(get_db)
) -> Response:
    service.register_device(db, user, payload.token, payload.platform)
    return Response(status_code=204)


@router.post("/conversations/{match_id}/calls", status_code=201)
def start_call(
    match_id: int,
    payload: CallIn,
    request: Request,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    return service.start_call(
        db,
        request.app.state.settings,
        _hub(request),
        _push(request),
        user,
        match_id,
        payload.kind,
        str(request.base_url),
    )


@router.post("/calls/{call_id}/accept")
def accept_call(
    call_id: str,
    request: Request,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    return service.accept_call(db, request.app.state.settings, _hub(request), user, call_id)


@router.post("/calls/{call_id}/decline", status_code=204)
def decline_call(
    call_id: str,
    request: Request,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> Response:
    service.decline_call(db, _hub(request), user, call_id)
    return Response(status_code=204)


@router.post("/calls/{call_id}/end", status_code=204)
def end_call(
    call_id: str,
    request: Request,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
) -> Response:
    service.end_call(db, _hub(request), user, call_id)
    return Response(status_code=204)


async def _announce(hub: Hub, factory, user_id: str, *, online: bool) -> None:
    public_id, partners = await anyio.to_thread.run_sync(service.presence_targets, factory, user_id)
    if public_id is None:
        return
    event = {
        "type": "presence",
        "user_id": public_id,
        "online": online,
        "last_active_at": utcnow().isoformat(),
    }
    for partner in partners:
        await hub.send(partner, event)


@router.websocket("/ws")
async def socket(websocket: WebSocket, token: str = Query(...)) -> None:
    """Temps réel : messages, « écrit… », présence et appels. Le jeton d'accès passe dans l'URL."""
    app = websocket.app
    user_id = decode_access_token(token, app.state.settings.jwt_secret)
    if user_id is None:
        await websocket.close(code=4401)
        return
    await websocket.accept()
    hub: Hub = app.state.hub
    factory = app.state.session_factory
    hub.connect(user_id, websocket)
    await _announce(hub, factory, user_id, online=True)
    try:
        while True:
            data = await websocket.receive_json()
            kind = data.get("type")
            if kind == "typing":
                match_id = int(data.get("conversation_id", 0))
                partner = await anyio.to_thread.run_sync(
                    service.partner_user_id, factory, user_id, match_id
                )
                if partner:
                    await hub.send(
                        partner,
                        {
                            "type": "typing",
                            "conversation_id": match_id,
                            "typing": bool(data.get("typing")),
                        },
                    )
            elif kind == "ping":
                await websocket.send_json({"type": "pong"})
    except (WebSocketDisconnect, ValueError):
        pass
    finally:
        hub.disconnect(user_id, websocket)
        # Même coupée en route, la connexion prévient les autres que la personne est partie.
        with anyio.CancelScope(shield=True):
            await anyio.to_thread.run_sync(service.touch_last_active, factory, user_id)
            await _announce(hub, factory, user_id, online=False)


__all__ = ["AppError", "router"]
