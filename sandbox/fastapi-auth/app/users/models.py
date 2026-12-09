import json
import uuid
from datetime import datetime

from sqlalchemy import Boolean, DateTime, Integer, String, Text, func
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base


class User(Base):
    __tablename__ = "users"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    email: Mapped[str] = mapped_column(String(254), unique=True)
    first_name: Mapped[str | None] = mapped_column(String(50), default=None)
    last_name: Mapped[str | None] = mapped_column(String(50), default=None)
    # Vide pour un compte créé uniquement via Google ou Facebook.
    password_hash: Mapped[str | None] = mapped_column(String(255), default=None)
    is_verified: Mapped[bool] = mapped_column(Boolean, default=False)
    failed_logins: Mapped[int] = mapped_column(Integer, default=0)
    locked_until: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), default=None)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    last_active_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), default=None)

    # Profil, rempli pendant la création du profil dans l'application.
    gender: Mapped[str | None] = mapped_column(String(1), default=None)  # "M" ou "F"
    # L'application envoie l'âge, jamais la date de naissance, et le met à jour elle-même.
    age: Mapped[int | None] = mapped_column(Integer, default=None)
    filiere: Mapped[str | None] = mapped_column(String(64), default=None)
    bio: Mapped[str | None] = mapped_column(String(500), default=None)
    interests_json: Mapped[str] = mapped_column(Text, default="[]", server_default="[]")
    profile_complete: Mapped[bool] = mapped_column(Boolean, default=False, server_default="0")
    # none, pending (document envoyé), approved, rejected, deferred (reportée : compte
    # supprimé à `verification_deadline` si rien n'est envoyé d'ici là).
    verification_status: Mapped[str] = mapped_column(
        String(16), default="none", server_default="none"
    )
    verification_deadline: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), default=None
    )

    @property
    def needs_identity(self) -> bool:
        return not (self.first_name and self.last_name)

    @property
    def interests(self) -> list[str]:
        try:
            value = json.loads(self.interests_json or "[]")
        except ValueError:
            return []
        return [v for v in value if isinstance(v, str)] if isinstance(value, list) else []

    @interests.setter
    def interests(self, value: list[str]) -> None:
        self.interests_json = json.dumps(value)
