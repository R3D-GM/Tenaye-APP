from datetime import date, datetime, time
from typing import Any

from pydantic import BaseModel

from app.schemas.profile import ProfileResponse


class SyncDocumentItem(BaseModel):
    id: str
    original_filename: str
    mime_type: str
    size_bytes: int
    document_type: str | None
    status: str
    created_at: datetime
    updated_at: datetime
    deleted_at: datetime | None


class SyncRecordItem(BaseModel):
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
    updated_at: datetime
    deleted_at: datetime | None


class SyncMedicationItem(BaseModel):
    id: str
    record_id: str
    name: str
    dosage: str | None
    frequency: str | None
    duration: str | None
    instructions: str | None
    updated_at: datetime
    deleted_at: datetime | None


class SyncReminderItem(BaseModel):
    id: str
    medication_id: str
    time_of_day: time
    timezone: str
    repeat_days: list[int]
    is_enabled: bool
    start_date: date | None
    end_date: date | None
    updated_at: datetime
    deleted_at: datetime | None


class SyncPullResponse(BaseModel):
    server_time: datetime
    profile: ProfileResponse | None
    documents: list[SyncDocumentItem]
    records: list[SyncRecordItem]
    medications: list[SyncMedicationItem]
    reminders: list[SyncReminderItem]
