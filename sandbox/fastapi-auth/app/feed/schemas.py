from typing import Literal

from pydantic import BaseModel, Field, field_validator, model_validator

from app.profile import catalog


class SwipeIn(BaseModel):
    impression_id: int = Field(ge=1)
    decision: Literal["like", "pass", "super_like"]
    dwell_ms: int | None = Field(default=None, ge=0, le=3_600_000)


class PreferencesIn(BaseModel):
    age_min: int | None = Field(default=None, ge=18, le=60)
    age_max: int | None = Field(default=None, ge=18, le=60)
    only_verified: bool | None = None
    filieres: list[str] | None = None

    @field_validator("filieres")
    @classmethod
    def _known_filieres(cls, value: list[str] | None) -> list[str] | None:
        if value is not None and (
            len(value) != len(set(value)) or any(item not in catalog.FILIERES for item in value)
        ):
            raise ValueError("unknown_filiere")
        return value

    @model_validator(mode="after")
    def _age_order(self) -> "PreferencesIn":
        if self.age_min is not None and self.age_max is not None and self.age_min > self.age_max:
            raise ValueError("invalid_age_range")
        return self


class TargetIn(BaseModel):
    user_id: int = Field(ge=1)


class ReportIn(TargetIn):
    reason: Literal["fake", "inappropriate", "harassment", "minor", "scam", "other"]
    details: str = Field(default="", max_length=500)
