"""Jetons d'accès LiveKit : un JWT HS256 signé avec le secret de l'API LiveKit."""

import time

import jwt

from app.config import Settings


def mint_token(
    settings: Settings, *, identity: str, name: str, room: str, ttl_seconds: int = 3600
) -> str:
    now = int(time.time())
    claims = {
        "iss": settings.livekit_api_key,
        "sub": identity,
        "name": name,
        "iat": now,
        "nbf": now,
        "exp": now + ttl_seconds,
        "video": {
            "room": room,
            "roomJoin": True,
            "canPublish": True,
            "canSubscribe": True,
            "canPublishData": True,
        },
    }
    return jwt.encode(claims, settings.livekit_api_secret, algorithm="HS256")
