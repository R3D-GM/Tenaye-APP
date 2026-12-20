from datetime import date
from decimal import Decimal

from pydantic import BaseModel, ConfigDict, Field, field_validator


class ProfileUpdateRequest(BaseModel):
    date_of_birth: date | None = None
    gender: str | None = Field(default=None, max_length=32)
    height_cm: Decimal | None = Field(default=None, ge=0, le=300)
    weight_kg: Decimal | None = Field(default=None, ge=0, le=500)
    blood_type: str | None = Field(default=None, max_length=3)
    allergies: list[str] = Field(default_factory=list)
    conditions: list[str] = Field(default_factory=list)
    emergency_contact_name: str | None = Field(default=None, max_length=200)
    emergency_contact_phone: str | None = Field(default=None, max_length=50)
    emergency_contact_relation: str | None = Field(default=None, max_length=100)

    @field_validator("gender")
    @classmethod
    def validate_gender(cls, value: str | None) -> str | None:
        if value is None:
            return None
        allowed = {"female", "male", "intergender", "non_binary", "prefer_not_to_say"}
        if value not in allowed:
            raise ValueError("Invalid gender value")
        return value

    @field_validator("blood_type")
    @classmethod
    def validate_blood_type(cls, value: str | None) -> str | None:
        if value is None:
            return None
        allowed = {"A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-"}
        if value not in allowed:
            raise ValueError("Invalid blood type")
        return value


class ProfileResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    date_of_birth: date | None
    gender: str | None
    height_cm: Decimal | None
    weight_kg: Decimal | None
    blood_type: str | None
    allergies: list[str]
    conditions: list[str]
    emergency_contact_name: str | None
    emergency_contact_phone: str | None
    emergency_contact_relation: str | None
