from pydantic import BaseModel, Field


class AssistantAskRequest(BaseModel):
    question: str = Field(min_length=1, max_length=1000)
    language: str = Field(default="auto", pattern=r"^(auto|en|am)$")
    image_base64: str | None = Field(default=None, max_length=10_000_000)
    image_mime_type: str | None = Field(default=None, max_length=100)


class AssistantAskResponse(BaseModel):
    answer: str
    disclaimer: str


class HealthTipItem(BaseModel):
    category: str
    title: str
    body: str


class HealthTipsResponse(BaseModel):
    tips: list[HealthTipItem]
    source: str
