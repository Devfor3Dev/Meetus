from typing import Literal

from pydantic import BaseModel, Field, model_validator


class SendIn(BaseModel):
    kind: Literal["text", "voice", "sticker", "gif", "image"] = "text"
    text: str | None = Field(default=None, max_length=4000)
    media_url: str | None = Field(default=None, max_length=1000)
    duration_ms: int | None = Field(default=None, ge=0, le=600_000)
    client_id: str | None = Field(default=None, max_length=64)

    @model_validator(mode="after")
    def _coherent(self) -> "SendIn":
        if self.kind == "text":
            self.text = (self.text or "").strip()
            if not self.text:
                raise ValueError("empty_text")
        elif not self.media_url or not self.media_url.startswith(("http://", "https://")):
            raise ValueError("media_url_required")
        return self


class DeviceIn(BaseModel):
    token: str = Field(min_length=10, max_length=300)
    platform: Literal["android", "ios"]


class CallIn(BaseModel):
    kind: Literal["voice", "video"]
