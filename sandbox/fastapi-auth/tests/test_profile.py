import struct
from pathlib import Path

from app.profile import rules
from tests.conftest import RecordingSender, bearer, error_code, login, verified_account

JPEG = b"\xff\xd8\xff\xe0" + b"\x00" * 64
PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64


def _box(kind: bytes, payload: bytes) -> bytes:
    return struct.pack(">I4s", 8 + len(payload), kind) + payload


def mp4(seconds: float, padding: int = 0) -> bytes:
    """Un faux MP4 qui n'a que ce que le serveur lit : `ftyp` puis `moov/mvhd` avec la durée."""
    mvhd = bytes([0]) + b"\0\0\0" + b"\0" * 8 + struct.pack(">II", 1000, int(seconds * 1000))
    mvhd += b"\0" * 80
    return _box(b"ftyp", b"isom\0\0\0\0") + _box(b"moov", _box(b"mvhd", mvhd)) + b"\0" * padding


def session(client, sender: RecordingSender) -> dict[str, str]:
    verified_account(client, sender)
    return bearer(login(client))


def upload(client, headers, kind: str, name: str, content: bytes):
    return client.post(
        "/me/media", headers=headers, data={"kind": kind}, files={"file": (name, content)}
    )


def document(client, headers, name: str = "carte.jpg", content: bytes = JPEG, doc="student_card"):
    return client.post(
        "/me/verification", headers=headers, data={"doc_type": doc}, files={"file": (name, content)}
    )


def fill_profile(client, headers) -> None:
    response = client.patch(
        "/me/profile",
        headers=headers,
        json={
            "gender": "F",
            "age": 23,
            "filiere": "fast-physique",
            "interests": ["foot-barca", "plat-pate", "musique-togo"],
            "bio": "Je suis en physique et je rigole fort.",
        },
    )
    assert response.status_code == 200


def test_everything_under_me_needs_a_session(client) -> None:
    assert client.patch("/me/profile", json={"age": 20}).status_code == 401
    assert client.post("/me/profile/complete").status_code == 401
    assert client.post("/me/verification/defer").status_code == 401
    assert client.delete("/me/media/x").status_code == 401


class TestProfile:
    def test_saves_age_and_filiere_id_and_returns_the_profile(
        self, client, sender: RecordingSender
    ) -> None:
        headers = session(client, sender)
        fill_profile(client, headers)

        me = client.get("/auth/me", headers=headers).json()

        assert me["age"] == 23
        assert me["gender"] == "F"
        assert me["filiere"] == "fast-physique"
        assert me["interests"] == ["foot-barca", "plat-pate", "musique-togo"]
        assert me["profile_complete"] is False

    def test_only_the_sent_fields_change(self, client, sender: RecordingSender) -> None:
        headers = session(client, sender)
        fill_profile(client, headers)

        client.patch("/me/profile", headers=headers, json={"age": 24})
        me = client.get("/auth/me", headers=headers).json()

        assert me["age"] == 24
        assert me["filiere"] == "fast-physique"

    def test_refuses_a_minor_an_unknown_filiere_and_unknown_interests(
        self, client, sender: RecordingSender
    ) -> None:
        headers = session(client, sender)

        for body in (
            {"age": 17},
            {"age": 120},
            {"gender": "X"},
            {"filiere": "inconnue"},
            {"interests": ["nimporte-quoi"]},
            {"interests": ["foot-barca", "foot-barca"]},
            {"bio": "x" * 501},
        ):
            response = client.patch("/me/profile", headers=headers, json=body)
            assert response.status_code == 422, body

    def test_refuses_more_than_ten_interests(self, client, sender: RecordingSender) -> None:
        from app.profile.catalog import INTERESTS

        headers = session(client, sender)
        response = client.patch(
            "/me/profile", headers=headers, json={"interests": sorted(INTERESTS)[:11]}
        )
        assert response.status_code == 422


class TestMedia:
    def test_accepts_a_photo_and_serves_it_back_to_its_owner_only(
        self, client, sender: RecordingSender
    ) -> None:
        headers = session(client, sender)

        response = upload(client, headers, "photo", "moi.JPG", JPEG)

        assert response.status_code == 201
        media = response.json()
        assert media["kind"] == "photo"
        assert client.get(media["url"], headers=headers).content == JPEG
        assert client.get(media["url"]).status_code == 401

    def test_accepts_a_short_video_and_refuses_a_long_one(
        self, client, sender: RecordingSender
    ) -> None:
        headers = session(client, sender)

        assert upload(client, headers, "video", "a.mp4", mp4(12.5)).status_code == 201
        assert upload(client, headers, "video", "b.mov", mp4(20)).status_code == 201
        long = upload(client, headers, "video", "c.mp4", mp4(20.5))
        assert long.status_code == 422
        assert error_code(long) == "video_too_long"

    def test_refuses_formats_that_are_not_allowed(self, client, sender: RecordingSender) -> None:
        headers = session(client, sender)

        for kind, name, content in (
            ("photo", "a.webp", JPEG),
            ("photo", "a.bmp", JPEG),
            ("video", "voix.m4a", mp4(5)),
            ("video", "a.avi", mp4(5)),
        ):
            response = upload(client, headers, kind, name, content)
            assert response.status_code == 415, name
            assert error_code(response) == "unsupported_media"

    def test_does_not_trust_the_extension(self, client, sender: RecordingSender) -> None:
        headers = session(client, sender)

        fake_photo = upload(client, headers, "photo", "a.jpg", b"<?php echo 1; ?>" + b"\0" * 64)
        fake_video = upload(client, headers, "video", "a.mp4", JPEG)
        photo_as_video = upload(client, headers, "photo", "a.jpg", mp4(5))

        assert fake_photo.status_code == fake_video.status_code == 415
        assert photo_as_video.status_code == 415

    def test_refuses_files_over_the_size_limit(self, client, sender: RecordingSender) -> None:
        headers = session(client, sender)

        heavy_photo = upload(
            client, headers, "photo", "a.jpg", JPEG + b"\0" * (rules.MAX_PHOTO_BYTES + 1)
        )
        heavy_video = upload(
            client, headers, "video", "a.mp4", mp4(5, padding=rules.MAX_VIDEO_BYTES + 1)
        )

        assert heavy_photo.status_code == heavy_video.status_code == 413
        assert error_code(heavy_photo) == "file_too_large"

    def test_stops_at_five_of_each_kind(self, client, sender: RecordingSender) -> None:
        headers = session(client, sender)
        for i in range(5):
            assert upload(client, headers, "photo", f"{i}.png", PNG).status_code == 201

        sixth = upload(client, headers, "photo", "6.png", PNG)

        assert sixth.status_code == 409
        assert error_code(sixth) == "media_limit_reached"
        # Les vidéos ont leur propre limite.
        assert upload(client, headers, "video", "a.mp4", mp4(5)).status_code == 201

    def test_deleting_removes_the_record_and_the_file(
        self, client, sender: RecordingSender, settings
    ) -> None:
        headers = session(client, sender)
        media = upload(client, headers, "photo", "a.jpg", JPEG).json()
        assert list(Path(settings.media_dir).rglob("*.jpg"))

        assert client.delete(f"/me/media/{media['id']}", headers=headers).status_code == 204

        assert not list(Path(settings.media_dir).rglob("*.jpg"))
        assert client.get(media["url"], headers=headers).status_code == 404

    def test_nobody_touches_the_media_of_someone_else(
        self, client, sender: RecordingSender
    ) -> None:
        owner = session(client, sender)
        media = upload(client, owner, "photo", "a.jpg", JPEG).json()
        verified_account(client, sender, "kofi@exemple.tg")
        other = bearer(login(client, "kofi@exemple.tg"))

        assert client.get(media["url"], headers=other).status_code == 404
        assert client.delete(f"/me/media/{media['id']}", headers=other).status_code == 404

    def test_unknown_kind_is_refused(self, client, sender: RecordingSender) -> None:
        headers = session(client, sender)
        assert upload(client, headers, "audio", "a.jpg", JPEG).status_code == 422


class TestVerification:
    def test_a_document_puts_the_account_in_review(self, client, sender: RecordingSender) -> None:
        headers = session(client, sender)

        assert document(client, headers).status_code == 201

        me = client.get("/auth/me", headers=headers).json()
        assert me["verification_status"] == "pending"
        assert me["verification_deadline"] is None

    def test_accepts_jpg_and_png_only_and_two_at_most(
        self, client, sender: RecordingSender
    ) -> None:
        headers = session(client, sender)

        assert document(client, headers, "a.gif", b"GIF89a" + b"\0" * 32).status_code == 415
        assert document(client, headers, "a.jpg", b"%PDF-1.4").status_code == 415
        assert document(client, headers, doc="passeport").status_code == 422
        assert document(client, headers, "a.png", PNG).status_code == 201
        assert document(client, headers).status_code == 201
        assert document(client, headers).status_code == 409

    def test_deferring_starts_a_seven_day_countdown_that_never_restarts(
        self, client, sender: RecordingSender
    ) -> None:
        headers = session(client, sender)

        first = client.post("/me/verification/defer", headers=headers).json()
        again = client.post("/me/verification/defer", headers=headers).json()

        assert first["verification_status"] == "deferred"
        assert first["deadline"] == again["deadline"]
        assert first["deadline"] != ""

    def test_deferring_does_nothing_once_a_document_is_in_review(
        self, client, sender: RecordingSender
    ) -> None:
        headers = session(client, sender)
        document(client, headers)

        result = client.post("/me/verification/defer", headers=headers).json()

        assert result["verification_status"] == "pending"
        assert result["deadline"] == ""

    def test_sending_a_document_after_deferring_stops_the_countdown(
        self, client, sender: RecordingSender
    ) -> None:
        headers = session(client, sender)
        client.post("/me/verification/defer", headers=headers)

        document(client, headers)

        me = client.get("/auth/me", headers=headers).json()
        assert me["verification_status"] == "pending"
        assert me["verification_deadline"] is None

    def test_removing_the_last_document_reopens_the_question(
        self, client, sender: RecordingSender
    ) -> None:
        headers = session(client, sender)
        doc_id = document(client, headers).json()["id"]

        assert client.delete(f"/me/verification/{doc_id}", headers=headers).status_code == 204

        assert client.get("/auth/me", headers=headers).json()["verification_status"] == "none"


class TestComplete:
    def test_refuses_a_profile_with_missing_parts(self, client, sender: RecordingSender) -> None:
        headers = session(client, sender)

        response = client.post("/me/profile/complete", headers=headers)

        assert response.status_code == 422
        assert error_code(response) == "profile_incomplete"
        for part in ("gender", "age", "filiere", "interests", "bio", "videos", "photos"):
            assert part in response.json()["error"]["message"]

    def test_needs_a_document_or_a_deferral(self, client, sender: RecordingSender) -> None:
        headers = session(client, sender)
        fill_profile(client, headers)
        upload(client, headers, "video", "a.mp4", mp4(8))
        upload(client, headers, "photo", "a.jpg", JPEG)

        refused = client.post("/me/profile/complete", headers=headers)
        assert refused.status_code == 422
        assert "verification" in refused.json()["error"]["message"]

        client.post("/me/verification/defer", headers=headers)
        assert client.post("/me/profile/complete", headers=headers).status_code == 200

    def test_complete_profile_with_a_document(self, client, sender: RecordingSender) -> None:
        headers = session(client, sender)
        fill_profile(client, headers)
        upload(client, headers, "video", "a.mp4", mp4(8))
        upload(client, headers, "photo", "a.jpg", JPEG)
        document(client, headers)

        response = client.post("/me/profile/complete", headers=headers)

        assert response.status_code == 200
        assert response.json() == {"profile_complete": True}
        assert client.get("/auth/me", headers=headers).json()["profile_complete"] is True
