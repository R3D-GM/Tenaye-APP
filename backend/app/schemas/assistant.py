from pydantic import BaseModel, Field


class AssistantAskRequest(BaseModel):
    question: str = Field(min_length=1, max_length=1000)
    language: str = Field(default="auto", pattern=r"^(auto|en|am)$")


class AssistantAskResponse(BaseModel):
    answer: str
    disclaimer: str
