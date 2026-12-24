from typing import Literal

from pydantic import BaseModel, Field, field_validator

from app.profile import catalog, rules


class ProfileIn(BaseModel):
    """Champs du profil. Seuls ceux qui sont envoyés changent."""

    gender: Literal["M", "F"] | None = None
    age: int | None = Field(default=None, ge=rules.MIN_AGE, le=rules.MAX_AGE)
    filiere: str | None = Field(default=None, max_length=64)
    interests: list[str] | None = Field(default=None, max_length=catalog.MAX_INTERESTS)
    bio: str | None = Field(default=None, max_length=rules.MAX_BIO)

    @field_validator("filiere")
    @classmethod
    def _known_filiere(cls, value: str | None) -> str | None:
        if value is not None and value not in catalog.FILIERES:
            raise ValueError("unknown_filiere")
        return value

    @field_validator("interests")
    @classmethod
    def _known_interests(cls, value: list[str] | None) -> list[str] | None:
        if value is None:
            return None
        if len(set(value)) != len(value) or any(v not in catalog.INTERESTS for v in value):
            raise ValueError("unknown_interest")
        return value

    @field_validator("bio")
    @classmethod
    def _clean_bio(cls, value: str | None) -> str | None:
        return None if value is None else value.strip()


class MediaOut(BaseModel):
    id: str
    kind: str
    url: str


class DocumentOut(BaseModel):
    id: str
    doc_type: str


class DeferOut(BaseModel):
    verification_status: str
    deadline: str


class CompleteOut(BaseModel):
    profile_complete: bool
