import json
from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, Index, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base
from app.security import utcnow


class FeedProfileId(Base):
    """Identifiant numérique attendu par l'application pour un compte UUID."""

    __tablename__ = "feed_profile_ids"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), unique=True, index=True
    )


class FeedMediaId(Base):
    """Identifiant numérique public d'un média de profil."""

    __tablename__ = "feed_media_ids"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    media_id: Mapped[str] = mapped_column(
        ForeignKey("profile_media.id", ondelete="CASCADE"), unique=True, index=True
    )


class FeedPreference(Base):
    __tablename__ = "feed_preferences"

    user_id: Mapped[str] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    age_min: Mapped[int] = mapped_column(Integer, default=18)
    age_max: Mapped[int] = mapped_column(Integer, default=60)
    only_verified: Mapped[bool] = mapped_column(default=False)
    filieres_json: Mapped[str] = mapped_column(Text, default="[]")

    @property
    def filieres(self) -> list[str]:
        try:
            value = json.loads(self.filieres_json or "[]")
        except ValueError:
            return []
        return [item for item in value if isinstance(item, str)] if isinstance(value, list) else []

    @filieres.setter
    def filieres(self, value: list[str]) -> None:
        self.filieres_json = json.dumps(value)


class FeedImpression(Base):
    """Profil proposé à une personne, avec la décision éventuelle."""

    __tablename__ = "feed_impressions"
    __table_args__ = (
        Index("ix_feed_imp_viewer_shown", "viewer_id", "shown_user_id", "shown_at"),
        Index("ix_feed_imp_shown_decision", "shown_user_id", "decision"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    request_id: Mapped[str] = mapped_column(String(36), index=True)
    viewer_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    shown_user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    media_id: Mapped[str | None] = mapped_column(
        ForeignKey("profile_media.id", ondelete="SET NULL"), default=None
    )
    position: Mapped[int] = mapped_column(Integer)
    shown_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    decision: Mapped[str] = mapped_column(String(10), default="")
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), default=None)
    dwell_ms: Mapped[int | None] = mapped_column(Integer, default=None)


class FeedMatch(Base):
    __tablename__ = "feed_matches"
    __table_args__ = (UniqueConstraint("user_a_id", "user_b_id", name="uq_feed_match_pair"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_a_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    user_b_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class FeedBlock(Base):
    __tablename__ = "feed_blocks"
    __table_args__ = (UniqueConstraint("blocker_id", "blocked_id", name="uq_feed_block_pair"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    blocker_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    blocked_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class FeedReport(Base):
    __tablename__ = "feed_reports"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    reporter_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    reported_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    reason: Mapped[str] = mapped_column(String(20))
    details: Mapped[str] = mapped_column(String(500), default="")
    status: Mapped[str] = mapped_column(String(10), default="open")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class FeedBoost(Base):
    __tablename__ = "feed_boosts"
    __table_args__ = (Index("ix_feed_boost_user_end", "user_id", "ends_at"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class FeedAction(Base):
    __tablename__ = "feed_actions"
    __table_args__ = (Index("ix_feed_action_user_kind_time", "user_id", "kind", "created_at"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    kind: Mapped[str] = mapped_column(String(12))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class FeedEvent(Base):
    __tablename__ = "feed_events"

    event_id: Mapped[str] = mapped_column(String(36), primary_key=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    type: Mapped[str] = mapped_column(String(32))
    source: Mapped[str] = mapped_column(String(8), default="app")
    occurred_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    received_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    request_id: Mapped[str | None] = mapped_column(String(36), default=None)
    subject_id: Mapped[int | None] = mapped_column(Integer, default=None)
    payload_json: Mapped[str] = mapped_column(Text, default="{}")
