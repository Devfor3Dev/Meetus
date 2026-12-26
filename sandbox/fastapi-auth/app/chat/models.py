import uuid
from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, Index, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base
from app.security import utcnow


class ChatMessage(Base):
    """Un message d'une discussion. La discussion, c'est le match (`feed_matches.id`)."""

    __tablename__ = "chat_messages"
    __table_args__ = (
        UniqueConstraint("match_id", "sender_id", "client_id", name="uq_chat_message_client"),
        Index("ix_chat_messages_match_created", "match_id", "id"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    match_id: Mapped[int] = mapped_column(ForeignKey("feed_matches.id", ondelete="CASCADE"))
    sender_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    # Identifiant créé par l'application : si elle renvoie le même message, il n'est pas doublé.
    client_id: Mapped[str | None] = mapped_column(String(64), default=None)
    kind: Mapped[str] = mapped_column(String(8))  # text, voice, sticker, gif, image
    text: Mapped[str | None] = mapped_column(Text, default=None)
    media_url: Mapped[str | None] = mapped_column(String(1000), default=None)
    duration_ms: Mapped[int | None] = mapped_column(Integer, default=None)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    delivered_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), default=None)
    read_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), default=None)


class ChatClear(Base):
    """« Effacer la discussion » ne vaut que pour celui qui l'a demandé."""

    __tablename__ = "chat_clears"
    __table_args__ = (UniqueConstraint("match_id", "user_id", name="uq_chat_clear"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    match_id: Mapped[int] = mapped_column(ForeignKey("feed_matches.id", ondelete="CASCADE"))
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    cleared_before_id: Mapped[int] = mapped_column(Integer)


class ChatFile(Base):
    """Photo ou vocal envoyé dans une discussion."""

    __tablename__ = "chat_files"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    match_id: Mapped[int] = mapped_column(ForeignKey("feed_matches.id", ondelete="CASCADE"))
    owner_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    path: Mapped[str] = mapped_column(String(300))
    content_type: Mapped[str] = mapped_column(String(48))
    size: Mapped[int] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class ChatCall(Base):
    __tablename__ = "chat_calls"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    match_id: Mapped[int] = mapped_column(ForeignKey("feed_matches.id", ondelete="CASCADE"))
    caller_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    callee_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    kind: Mapped[str] = mapped_column(String(5))  # voice ou video
    # ringing, accepted, declined, ended, missed
    status: Mapped[str] = mapped_column(String(8), default="ringing")
    room: Mapped[str] = mapped_column(String(64))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    answered_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), default=None)
    ended_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), default=None)


class ChatDevice(Base):
    """Jeton de notification push (FCM) d'un téléphone."""

    __tablename__ = "chat_devices"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    token: Mapped[str] = mapped_column(String(300), unique=True)
    platform: Mapped[str] = mapped_column(String(8))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
