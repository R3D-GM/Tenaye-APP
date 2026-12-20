from datetime import date, time

from pydantic import BaseModel, Field


class ReminderCreateRequest(BaseModel):
    time_of_day: time
    timezone: str = Field(min_length=1, max_length=64)
    repeat_days: list[int] = Field(min_length=1, max_length=7)
    is_enabled: bool = True
    start_date: date | None = None
    end_date: date | None = None


class ReminderUpdateRequest(BaseModel):
    time_of_day: time | None = None
    timezone: str | None = Field(default=None, min_length=1, max_length=64)
    repeat_days: list[int] | None = None
    is_enabled: bool | None = None
    start_date: date | None = None
    end_date: date | None = None


class ReminderResponse(BaseModel):
    id: str
    medication_id: str
    time_of_day: time
    timezone: str
    repeat_days: list[int]
    is_enabled: bool
    start_date: date | None
    end_date: date | None


class MedicationResponse(BaseModel):
    id: str
    name: str
    dosage: str | None
    frequency: str | None
    duration: str | None
    instructions: str | None
