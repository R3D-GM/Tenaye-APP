from datetime import datetime

from pydantic import BaseModel, ConfigDict


class ExtractionJobResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    attempt: int
    status: str
    ocr_provider: str
    llm_model: str | None
    error_code: str | None
    error_message: str | None
    started_at: datetime | None
    finished_at: datetime | None


class DocumentResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    original_filename: str
    mime_type: str
    size_bytes: int
    document_type: str | None
    status: str
    created_at: datetime
    updated_at: datetime
