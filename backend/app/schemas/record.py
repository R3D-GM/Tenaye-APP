from datetime import date, datetime
from typing import Any

from pydantic import BaseModel, ConfigDict


class ExtractedRecordResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    document_id: str
    status: str
    document_type: str
    raw_json: dict[str, Any]
    confirmed_json: dict[str, Any] | None
    schema_version: int
    hospital_name: str | None
    diagnosis_date: date | None
    confirmed_at: datetime | None
    rejected_at: datetime | None


class ConfirmRecordRequest(BaseModel):
    confirmed_json: dict[str, Any]
