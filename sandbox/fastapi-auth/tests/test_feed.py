import uuid
from datetime import UTC, datetime, timedelta

from app.feed.models import FeedEvent, FeedMatch
from app.profile.models import Media
from app.security import encode_access_token
from app.users.models import User


def test_feed_requires_an_authenticated_user(client) -> None:
    response = client.get("/feed/")

    assert response.status_code == 401
    assert response.json()["error"]["code"] == "unauthorized"


def _account(client, settings, tmp_path, name: str, gender: str):
    with client.app.state.session_factory() as db:
        user = User(
            email=f"{name}@exemple.tg",
            first_name=name,
            last_name="Test",
            is_verified=True,
            gender=gender,
            age=23,
            filiere="fast-physique",
            bio=f"Profil de {name}",
            profile_complete=True,
            verification_status="approved",
        )
        db.add(user)
        db.flush()
        for kind, extension, content_type, data in (
            ("video", "mp4", "video/mp4", b"sandbox-video"),
            ("photo", "jpg", "image/jpeg", b"\xff\xd8\xffsandbox-photo"),
        ):
            path = tmp_path / f"{name}-{kind}.{extension}"
            path.write_bytes(data)
            db.add(
                Media(
                    user_id=user.id,
                    kind=kind,
                    path=str(path),
                    content_type=content_type,
                    size=len(data),
                )
            )
        db.commit()
        user_id = user.id

    token = encode_access_token(user_id, settings.jwt_secret, settings.access_token_ttl_seconds)
    return {"Authorization": f"Bearer {token}"}


def test_feed_returns_flutter_compatible_cards_and_serves_all_media(
    client, settings, tmp_path
) -> None:
    viewer = _account(client, settings, tmp_path, "awa", "F")
    _account(client, settings, tmp_path, "kossi", "M")

    response = client.get("/feed/?size=10", headers=viewer)

    assert response.status_code == 200
    body = response.json()
    assert len(body["request_id"]) == 36
    assert len(body["items"]) == 1
    item = body["items"][0]
    assert isinstance(item["impression_id"], int)
    assert isinstance(item["profile"]["id"], int)
    assert item["profile"]["first_name"] == "kossi"
    assert [media["kind"] for media in item["profile"]["media"]] == ["video", "photo"]
    assert all(isinstance(media["id"], int) for media in item["profile"]["media"])

    for media in item["profile"]["media"]:
        assert media["url"].startswith("http://testserver/")
        media_response = client.get(media["url"])
        assert media_response.status_code == 200
    tampered_url = item["profile"]["media"][0]["url"].replace("token=", "token=x", 1)
    assert client.get(tampered_url).status_code == 404

    swipe = client.post(
        "/feed/swipes/",
        headers=viewer,
        json={"impression_id": item["impression_id"], "decision": "like", "dwell_ms": 1200},
    )
    assert swipe.status_code == 200
    assert swipe.json() == {"matched": False, "match_id": None}
    assert (
        client.post(
            "/feed/swipes/",
            headers=viewer,
            json={"impression_id": item["impression_id"], "decision": "like"},
        ).json()
        == swipe.json()
    )
    assert client.get("/feed/", headers=viewer).json()["items"] == []


def test_feed_reports_online_and_last_active_profiles(client, settings, tmp_path) -> None:
    viewer = _account(client, settings, tmp_path, "presence-viewer", "F")
    stale_viewer = _account(client, settings, tmp_path, "presence-stale-viewer", "F")
    candidate = _account(client, settings, tmp_path, "presence-candidate", "M")
    client.get("/feed/entitlements/", headers=candidate)

    response = client.get("/feed/", headers=viewer)
    profile = response.json()["items"][0]["profile"]
    assert profile["is_online"] is True
    assert datetime.fromisoformat(profile["last_active_at"]).tzinfo is not None

    with client.app.state.session_factory() as db:
        candidate_user = db.query(User).filter_by(email="presence-candidate@exemple.tg").one()
        candidate_user.last_active_at = datetime.now(UTC) - timedelta(minutes=6)
        db.commit()

    profile = client.get("/feed/", headers=stale_viewer).json()["items"][0]["profile"]
    assert profile["is_online"] is False
    assert profile["last_active_at"] is not None


def test_mutual_likes_create_a_match(client, settings, tmp_path) -> None:
    woman = _account(client, settings, tmp_path, "ama", "F")
    man = _account(client, settings, tmp_path, "yawo", "M")

    woman_item = client.get("/feed/", headers=woman).json()["items"][0]
    assert (
        client.post(
            "/feed/swipes/",
            headers=woman,
            json={"impression_id": woman_item["impression_id"], "decision": "like"},
        ).json()["matched"]
        is False
    )

    man_item = client.get("/feed/", headers=man).json()["items"][0]
    matched = client.post(
        "/feed/swipes/",
        headers=man,
        json={"impression_id": man_item["impression_id"], "decision": "like"},
    )
    assert matched.status_code == 200
    assert matched.json()["matched"] is True
    assert isinstance(matched.json()["match_id"], int)
    with client.app.state.session_factory() as db:
        assert db.query(FeedMatch).count() == 1


def test_preferences_entitlements_and_boost(client, settings, tmp_path) -> None:
    viewer = _account(client, settings, tmp_path, "esi", "F")

    default_preferences = client.get("/feed/preferences/", headers=viewer)
    assert default_preferences.json() == {
        "age_min": 18,
        "age_max": 60,
        "only_verified": False,
        "filieres": [],
    }
    updated = client.put(
        "/feed/preferences/",
        headers=viewer,
        json={"age_min": 20, "age_max": 30, "only_verified": True, "filieres": ["fast-physique"]},
    )
    assert updated.status_code == 200
    assert updated.json()["filieres"] == ["fast-physique"]
    assert (
        client.put(
            "/feed/preferences/", headers=viewer, json={"age_min": 31, "age_max": 20}
        ).status_code
        == 422
    )

    entitlements = client.get("/feed/entitlements/", headers=viewer).json()
    assert entitlements["plan"] == "medium"
    assert entitlements["rewind"]["remaining"] == 1
    assert entitlements["super_likes"]["remaining"] == 1
    assert entitlements["boost"]["remaining"] == 1

    started = client.post("/feed/boost/", headers=viewer)
    assert started.status_code == 201
    assert datetime.fromisoformat(started.json()["active_until"]).tzinfo is not None
    assert client.post("/feed/boost/", headers=viewer).json()["error"]["code"] == "boost_active"


def test_block_and_report_use_feed_profile_ids(client, settings, tmp_path) -> None:
    viewer = _account(client, settings, tmp_path, "afi", "F")
    _account(client, settings, tmp_path, "komla", "M")
    item = client.get("/feed/", headers=viewer).json()["items"][0]
    profile_id = item["profile"]["id"]

    reported = client.post(
        "/feed/report/", headers=viewer, json={"user_id": profile_id, "reason": "fake"}
    )
    assert reported.status_code == 201
    assert reported.json() == {"reported": True}
    assert client.post("/feed/block/", headers=viewer, json={"user_id": profile_id}).json() == {
        "blocked": True
    }
    assert client.get("/feed/", headers=viewer).json()["items"] == []


def test_events_are_validated_and_idempotent(client, settings, tmp_path) -> None:
    viewer = _account(client, settings, tmp_path, "dela", "F")
    event = {
        "event_id": str(uuid.uuid4()),
        "type": "session_start",
        "occurred_at": datetime.now(UTC).isoformat(),
    }

    first = client.post("/events/", headers=viewer, json={"events": [event]})
    second = client.post("/events/", headers=viewer, json={"events": [event]})
    assert first.json() == {"accepted": 1, "duplicates": 0, "rejected": []}
    assert second.json() == {"accepted": 0, "duplicates": 1, "rejected": []}
    assert client.post("/events/", headers=viewer, json={"events": "invalid"}).status_code == 422
    invalid_type = {
        "event_id": str(uuid.uuid4()),
        "type": ["not", "a", "type"],
        "occurred_at": datetime.now(UTC).isoformat(),
    }
    rejected = client.post("/events/", headers=viewer, json={"events": [invalid_type]})
    assert rejected.json()["rejected"] == [{"index": 0, "code": "unknown_type"}]

    with client.app.state.session_factory() as db:
        assert db.query(FeedEvent).filter_by(event_id=event["event_id"]).count() == 1


def test_rewind_and_super_like_quotas(client, settings, tmp_path) -> None:
    viewer = _account(client, settings, tmp_path, "sena", "F")
    _account(client, settings, tmp_path, "koffi", "M")
    _account(client, settings, tmp_path, "kodjo", "M")
    items = client.get("/feed/?size=10", headers=viewer).json()["items"]
    assert len(items) == 2

    passed = client.post(
        "/feed/swipes/",
        headers=viewer,
        json={"impression_id": items[0]["impression_id"], "decision": "pass"},
    )
    assert passed.status_code == 200
    rewind = client.post("/feed/rewind/", headers=viewer)
    assert rewind.status_code == 200
    assert rewind.json()["item"]["impression_id"] == items[0]["impression_id"]
    assert client.get("/feed/entitlements/", headers=viewer).json()["rewind"]["remaining"] == 0

    first_super_like = client.post(
        "/feed/swipes/",
        headers=viewer,
        json={"impression_id": items[0]["impression_id"], "decision": "super_like"},
    )
    assert first_super_like.status_code == 200
    second_super_like = client.post(
        "/feed/swipes/",
        headers=viewer,
        json={"impression_id": items[1]["impression_id"], "decision": "super_like"},
    )
    assert second_super_like.status_code == 403
    assert second_super_like.json()["error"]["code"] == "entitlement_required"
