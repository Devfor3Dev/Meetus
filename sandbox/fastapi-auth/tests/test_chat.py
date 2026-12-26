from datetime import timedelta

import jwt
import pytest
from fastapi.testclient import TestClient

from app.chat.models import ChatMessage
from app.database import Base
from app.feed.models import FeedBlock, FeedMatch
from app.main import create_app
from app.profile.models import Media
from app.security import encode_access_token, utcnow
from app.users.models import User


class RecordingPush:
    def __init__(self) -> None:
        self.sent: list[tuple[list[str], str, str, dict[str, str]]] = []

    def send(self, tokens, title, body, data) -> None:
        self.sent.append((tokens, title, body, data))


@pytest.fixture
def push() -> RecordingPush:
    return RecordingPush()


@pytest.fixture
def chat_client(settings, push, sender, google, facebook, tmp_path):
    # Fichier SQLite plutôt que la mémoire : le temps réel passe par plusieurs threads.
    settings.database_url = f"sqlite:///{tmp_path}/chat.db"
    app = create_app(settings, {"google": google, "facebook": facebook}, sender, push)
    Base.metadata.create_all(app.state.engine)
    # `with` : toutes les connexions partagent la même boucle d'évènements, comme sous uvicorn.
    with TestClient(app) as client:
        yield client


def _account(client, settings, tmp_path, name: str, gender: str):
    with client.app.state.session_factory() as db:
        user = User(
            email=f"{name}@exemple.tg",
            first_name=name,
            last_name="Test",
            is_verified=True,
            gender=gender,
            age=23,
            profile_complete=True,
            verification_status="approved",
        )
        db.add(user)
        db.flush()
        path = tmp_path / f"{name}.jpg"
        path.write_bytes(b"\xff\xd8\xffphoto")
        db.add(
            Media(user_id=user.id, kind="photo", path=str(path), content_type="image/jpeg", size=8)
        )
        db.commit()
        user_id = user.id
    token = encode_access_token(user_id, settings.jwt_secret, settings.access_token_ttl_seconds)
    return {"Authorization": f"Bearer {token}"}, user_id, token


def _match(client, first_id: str, second_id: str, age: timedelta = timedelta(0)) -> int:
    a, b = sorted((first_id, second_id))
    with client.app.state.session_factory() as db:
        match = FeedMatch(user_a_id=a, user_b_id=b, created_at=utcnow() - age)
        db.add(match)
        db.commit()
        return match.id


@pytest.fixture
def pair(chat_client, settings, tmp_path):
    """Une fille (awa), un garçon (kossi) et leur match."""
    awa = _account(chat_client, settings, tmp_path, "awa", "F")
    kossi = _account(chat_client, settings, tmp_path, "kossi", "M")
    match_id = _match(chat_client, awa[1], kossi[1])
    return awa, kossi, match_id


def _next(ws, kind: str) -> dict:
    """Prochain évènement d'un type donné (les annonces de présence arrivent dans le désordre)."""
    for _ in range(10):
        event = ws.receive_json()
        if event["type"] == kind:
            return event
    raise AssertionError(f"évènement {kind} jamais reçu")


def _send(client, headers, match_id: int, text: str = "Salut", **extra):
    return client.post(
        f"/chat/conversations/{match_id}/messages",
        headers=headers,
        json={"kind": "text", "text": text} | extra,
    )


def test_conversations_need_a_session(chat_client) -> None:
    assert chat_client.get("/chat/conversations").status_code == 401


def test_my_profile_gives_my_signup_photo(chat_client, pair) -> None:
    (awa, _, _), _, _ = pair

    body = chat_client.get("/chat/me", headers=awa).json()

    assert body["first_name"] == "awa"
    assert body["avatar_url"].startswith("http://testserver/chat/avatar/")
    assert chat_client.get(body["avatar_url"]).content == b"\xff\xd8\xffphoto"


def test_a_new_match_is_listed_with_its_deadline(chat_client, pair) -> None:
    (awa, _, _), (kossi, _, _), match_id = pair

    body = chat_client.get("/chat/conversations", headers=awa).json()

    assert [c["id"] for c in body["items"]] == [match_id]
    item = body["items"][0]
    assert item["partner"]["first_name"] == "kossi"
    assert item["partner"]["avatar_url"].startswith("http://testserver/chat/avatar/")
    assert chat_client.get(item["partner"]["avatar_url"]).content == b"\xff\xd8\xffphoto"
    assert chat_client.get(item["partner"]["avatar_url"] + "x").status_code == 404
    assert item["started"] is False
    assert item["can_write"] is True
    assert (
        chat_client.get("/chat/conversations", headers=kossi).json()["items"][0]["can_write"]
        is False
    )


def test_only_the_girl_can_start_the_conversation(chat_client, pair) -> None:
    (awa, _, _), (kossi, _, _), match_id = pair

    refused = _send(chat_client, kossi, match_id)
    assert refused.status_code == 403
    assert refused.json()["error"]["code"] == "girl_must_start"

    assert _send(chat_client, awa, match_id, "Coucou").status_code == 201
    assert _send(chat_client, kossi, match_id, "Hey !").status_code == 201

    items = chat_client.get(f"/chat/conversations/{match_id}/messages", headers=kossi).json()[
        "items"
    ]
    assert [m["text"] for m in items] == ["Coucou", "Hey !"]
    assert [m["from_me"] for m in items] == [False, True]


def test_a_conversation_without_message_expires_after_24_hours(
    chat_client, settings, tmp_path
) -> None:
    awa = _account(chat_client, settings, tmp_path, "awa", "F")
    kossi = _account(chat_client, settings, tmp_path, "kossi", "M")
    match_id = _match(chat_client, awa[1], kossi[1], age=timedelta(hours=25))

    assert chat_client.get("/chat/conversations", headers=awa[0]).json()["items"] == []
    late = _send(chat_client, awa[0], match_id)
    assert late.status_code == 410
    assert late.json()["error"]["code"] == "conversation_expired"


def test_a_started_conversation_never_expires(chat_client, settings, tmp_path) -> None:
    awa = _account(chat_client, settings, tmp_path, "awa", "F")
    kossi = _account(chat_client, settings, tmp_path, "kossi", "M")
    match_id = _match(chat_client, awa[1], kossi[1], age=timedelta(hours=23))
    assert _send(chat_client, awa[0], match_id).status_code == 201

    with chat_client.app.state.session_factory() as db:
        match = db.get(FeedMatch, match_id)
        match.created_at = utcnow() - timedelta(days=10)
        db.commit()

    assert len(chat_client.get("/chat/conversations", headers=kossi[0]).json()["items"]) == 1
    assert _send(chat_client, kossi[0], match_id, "Désolé du retard").status_code == 201


def test_resending_the_same_client_id_does_not_duplicate(chat_client, pair) -> None:
    (awa, _, _), _, match_id = pair

    first = _send(chat_client, awa, match_id, "Salut", client_id="abc")
    again = _send(chat_client, awa, match_id, "Salut", client_id="abc")

    assert first.json()["id"] == again.json()["id"]
    assert (
        len(
            chat_client.get(f"/chat/conversations/{match_id}/messages", headers=awa).json()["items"]
        )
        == 1
    )


def test_reading_marks_messages_and_clears_the_counter(chat_client, pair) -> None:
    (awa, _, _), (kossi, _, _), match_id = pair
    _send(chat_client, awa, match_id, "Un")
    _send(chat_client, awa, match_id, "Deux")

    assert chat_client.get("/chat/conversations", headers=kossi).json()["items"][0]["unread"] == 2
    assert chat_client.post(f"/chat/conversations/{match_id}/read", headers=kossi).json() == {
        "read": 2
    }
    assert chat_client.get("/chat/conversations", headers=kossi).json()["items"][0]["unread"] == 0
    statuses = [
        m["status"]
        for m in chat_client.get(f"/chat/conversations/{match_id}/messages", headers=awa).json()[
            "items"
        ]
    ]
    assert statuses == ["read", "read"]


def test_clearing_only_empties_my_side(chat_client, pair) -> None:
    (awa, _, _), (kossi, _, _), match_id = pair
    _send(chat_client, awa, match_id, "Un")

    assert (
        chat_client.delete(f"/chat/conversations/{match_id}/messages", headers=kossi).status_code
        == 204
    )

    assert (
        chat_client.get(f"/chat/conversations/{match_id}/messages", headers=kossi).json()["items"]
        == []
    )
    assert (
        len(
            chat_client.get(f"/chat/conversations/{match_id}/messages", headers=awa).json()["items"]
        )
        == 1
    )
    _send(chat_client, kossi, match_id, "Après")
    assert [
        m["text"]
        for m in chat_client.get(f"/chat/conversations/{match_id}/messages", headers=kossi).json()[
            "items"
        ]
    ] == ["Après"]


def test_a_blocked_conversation_disappears(chat_client, pair) -> None:
    (awa, awa_id, _), (_, kossi_id, _), match_id = pair
    with chat_client.app.state.session_factory() as db:
        db.add(FeedBlock(blocker_id=kossi_id, blocked_id=awa_id))
        db.commit()

    assert chat_client.get("/chat/conversations", headers=awa).json()["items"] == []
    assert _send(chat_client, awa, match_id).status_code == 404


def test_outsiders_cannot_read_or_write(chat_client, pair, settings, tmp_path) -> None:
    _, _, match_id = pair
    stranger = _account(chat_client, settings, tmp_path, "intrus", "F")[0]

    assert (
        chat_client.get(f"/chat/conversations/{match_id}/messages", headers=stranger).status_code
        == 404
    )
    assert _send(chat_client, stranger, match_id).status_code == 404


def test_message_validation(chat_client, pair) -> None:
    (awa, _, _), _, match_id = pair
    url = f"/chat/conversations/{match_id}/messages"

    assert (
        chat_client.post(url, headers=awa, json={"kind": "text", "text": "   "}).status_code == 422
    )
    assert chat_client.post(url, headers=awa, json={"kind": "gif"}).status_code == 422
    ok = chat_client.post(
        url, headers=awa, json={"kind": "gif", "media_url": "https://media.giphy.com/x.gif"}
    )
    assert ok.status_code == 201


def test_files_are_served_only_with_their_token(chat_client, pair) -> None:
    (awa, _, _), _, match_id = pair

    bad = chat_client.post(
        f"/chat/conversations/{match_id}/files",
        headers=awa,
        files={"file": ("x.txt", b"nope", "text/plain")},
    )
    assert bad.status_code == 415
    uploaded = chat_client.post(
        f"/chat/conversations/{match_id}/files",
        headers=awa,
        files={"file": ("v.m4a", b"voice-bytes", "audio/mp4")},
    )
    assert uploaded.status_code == 201
    url = uploaded.json()["url"]
    assert chat_client.get(url).content == b"voice-bytes"
    assert chat_client.get(url.replace("token=", "token=x", 1)).status_code == 404


def test_the_file_type_is_deduced_from_the_extension(chat_client, pair) -> None:
    (awa, _, _), _, match_id = pair

    sent = chat_client.post(
        f"/chat/conversations/{match_id}/files",
        headers=awa,
        files={"file": ("vocal.m4a", b"voice", "application/octet-stream")},
    )

    assert sent.status_code == 201


def test_websocket_delivers_messages_typing_and_presence(chat_client, pair) -> None:
    (awa, _, awa_token), (kossi, _, kossi_token), match_id = pair
    # L'appli charge la liste avant d'ouvrir le canal : chaque compte y reçoit son identifiant.
    chat_client.get("/chat/conversations", headers=awa)
    chat_client.get("/chat/conversations", headers=kossi)

    with chat_client.websocket_connect(f"/chat/ws?token={kossi_token}") as kossi_ws:
        with chat_client.websocket_connect(f"/chat/ws?token={awa_token}") as awa_ws:
            presence = _next(kossi_ws, "presence")
            assert presence["online"] is True

            awa_ws.send_json({"type": "typing", "conversation_id": match_id, "typing": True})
            typing = _next(kossi_ws, "typing")
            assert typing == {"type": "typing", "conversation_id": match_id, "typing": True}

            sent = _send(chat_client, awa, match_id, "Coucou")
            event = _next(kossi_ws, "message.new")
            assert event["message"]["text"] == "Coucou"
            assert event["message"]["from_me"] is False
            assert (
                sent.json()["status"] == "delivered"
            )  # il est connecté : le message lui est arrivé

            chat_client.post(f"/chat/conversations/{match_id}/read", headers=kossi)
            status = _next(awa_ws, "message.status")
            assert status["status"] == "read"
        offline = _next(kossi_ws, "presence")
        while offline["online"]:
            offline = _next(kossi_ws, "presence")
        assert offline["online"] is False


def test_websocket_rejects_a_bad_token(chat_client) -> None:
    from starlette.websockets import WebSocketDisconnect

    with (
        pytest.raises(WebSocketDisconnect),
        chat_client.websocket_connect("/chat/ws?token=nope") as ws,
    ):
        ws.receive_json()


def test_offline_partner_gets_a_push(chat_client, pair, push) -> None:
    (awa, _, _), (kossi, _, _), match_id = pair
    chat_client.post(
        "/chat/devices", headers=kossi, json={"token": "t" * 40, "platform": "android"}
    )

    _send(chat_client, awa, match_id, "Tu dors ?")

    assert push.sent == [
        (["t" * 40], "awa", "Tu dors ?", {"type": "message", "conversation_id": str(match_id)})
    ]


def test_calls_open_after_the_first_message_and_hand_out_livekit_tokens(
    chat_client, pair, settings
) -> None:
    (awa, _, _), (kossi, _, kossi_token), match_id = pair

    early = chat_client.post(
        f"/chat/conversations/{match_id}/calls", headers=awa, json={"kind": "voice"}
    )
    assert early.status_code == 403
    assert early.json()["error"]["code"] == "call_not_allowed"
    _send(chat_client, awa, match_id)

    with chat_client.websocket_connect(f"/chat/ws?token={kossi_token}") as kossi_ws:
        started = chat_client.post(
            f"/chat/conversations/{match_id}/calls", headers=awa, json={"kind": "video"}
        )
        assert started.status_code == 201
        call = started.json()
        claims = jwt.decode(call["token"], settings.livekit_api_secret, algorithms=["HS256"])
        assert claims["video"]["room"] == call["room"]
        assert claims["iss"] == settings.livekit_api_key
        assert call["livekit_url"] == settings.livekit_url

        invite = _next(kossi_ws, "call.invite")
        assert invite["call"]["id"] == call["call_id"]
        assert invite["call"]["kind"] == "video"
        assert invite["call"]["caller"]["first_name"] == "awa"

        assert (
            chat_client.post(
                f"/chat/conversations/{match_id}/calls", headers=kossi, json={"kind": "voice"}
            ).status_code
            == 409
        )
        answer = chat_client.post(f"/chat/calls/{call['call_id']}/accept", headers=kossi)
        assert answer.status_code == 200
        assert answer.json()["room"] == call["room"]
        assert answer.json()["token"] != call["token"]

        assert (
            chat_client.post(f"/chat/calls/{call['call_id']}/end", headers=awa).status_code == 204
        )
        ended = _next(kossi_ws, "call.ended")
        assert ended == {"type": "call.ended", "call_id": call["call_id"], "status": "ended"}


def test_a_call_can_be_declined_and_a_late_answer_is_missed(chat_client, pair) -> None:
    (awa, _, _), (kossi, _, _), match_id = pair
    _send(chat_client, awa, match_id)

    call = chat_client.post(
        f"/chat/conversations/{match_id}/calls", headers=awa, json={"kind": "voice"}
    ).json()
    assert (
        chat_client.post(f"/chat/calls/{call['call_id']}/decline", headers=kossi).status_code == 204
    )
    assert (
        chat_client.post(f"/chat/calls/{call['call_id']}/accept", headers=kossi).status_code == 409
    )

    second = chat_client.post(
        f"/chat/conversations/{match_id}/calls", headers=awa, json={"kind": "voice"}
    ).json()
    from app.chat.models import ChatCall

    with chat_client.app.state.session_factory() as db:
        row = db.get(ChatCall, second["call_id"])
        row.created_at = utcnow() - timedelta(seconds=120)
        db.commit()
    late = chat_client.post(f"/chat/calls/{second['call_id']}/accept", headers=kossi)
    assert late.status_code == 410
    assert late.json()["error"]["code"] == "call_missed"


def test_nobody_but_the_two_people_can_touch_a_call(chat_client, pair, settings, tmp_path) -> None:
    (awa, _, _), _, match_id = pair
    _send(chat_client, awa, match_id)
    call = chat_client.post(
        f"/chat/conversations/{match_id}/calls", headers=awa, json={"kind": "voice"}
    ).json()
    stranger = _account(chat_client, settings, tmp_path, "intrus", "M")[0]

    assert (
        chat_client.post(f"/chat/calls/{call['call_id']}/accept", headers=stranger).status_code
        == 404
    )
    assert (
        chat_client.post(f"/chat/calls/{call['call_id']}/end", headers=stranger).status_code == 404
    )


def test_message_rows_are_ordered_and_paginated(chat_client, pair) -> None:
    (awa, _, _), (kossi, _, _), match_id = pair
    _send(chat_client, awa, match_id, "1")
    for n in range(2, 6):
        _send(chat_client, kossi if n % 2 == 0 else awa, match_id, str(n))

    page = chat_client.get(f"/chat/conversations/{match_id}/messages?limit=2", headers=awa).json()[
        "items"
    ]
    assert [m["text"] for m in page] == ["4", "5"]
    older = chat_client.get(
        f"/chat/conversations/{match_id}/messages?limit=2&before={page[0]['id']}", headers=awa
    ).json()["items"]
    assert [m["text"] for m in older] == ["2", "3"]
    with chat_client.app.state.session_factory() as db:
        assert db.query(ChatMessage).count() == 5
