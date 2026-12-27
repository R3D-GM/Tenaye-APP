from pydantic import BaseModel, Field


class ChatHistoryItem(BaseModel):
    question: str = Field(min_length=1, max_length=1000)
    answer: str = Field(min_length=1, max_length=4000)


class AssistantAskRequest(BaseModel):
    question: str = Field(default="", max_length=1000)
    language: str = Field(default="auto", pattern=r"^(auto|en|am)$")
    image_base64: str | None = Field(default=None, max_length=10_000_000)
    image_mime_type: str | None = Field(default=None, max_length=100)
    audio_base64: str | None = Field(default=None, max_length=10_000_000)
    audio_mime_type: str | None = Field(default=None, max_length=100)
    history: list[ChatHistoryItem] = Field(default_factory=list, max_length=10)
    speak: bool = False


class AssistantAskResponse(BaseModel):
    answer: str
    transcript: str | None = None
    disclaimer: str | None = None
    audio_base64: str | None = None


class AssistantSpeakRequest(BaseModel):
    text: str = Field(min_length=1, max_length=3000)


class HealthTipItem(BaseModel):
    category: str
    title: str
    body: str


class HealthTipsResponse(BaseModel):
    tips: list[HealthTipItem]
    source: str
