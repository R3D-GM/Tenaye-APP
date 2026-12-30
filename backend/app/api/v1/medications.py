from datetime import UTC, datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.models.medication import Medication
from app.models.reminder import Reminder
from app.schemas.medication import (
    MedicationResponse,
    ReminderCreateRequest,
    ReminderResponse,
    ReminderUpdateRequest,
)
from app.services.auth import get_active_user

router = APIRouter(prefix="/medications", tags=["medications"])
_bearer_scheme = HTTPBearer(auto_error=False)
DatabaseSession = Annotated[Session, Depends(get_db)]


def _require_user(
    credentials: HTTPAuthorizationCredentials | None,
    db: Session,
):
    if credentials is None or credentials.scheme.lower() != "bearer":
        from fastapi import status

        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Not authenticated",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return get_active_user(db, credentials.credentials)


@router.get("", response_model=list[MedicationResponse])
def list_medications(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> list[MedicationResponse]:
    user = _require_user(credentials, db)
    medications = db.scalars(
        select(Medication)
        .where(Medication.user_id == user.id, Medication.deleted_at.is_(None))
        .order_by(Medication.created_at.desc())
    ).all()
    return [
        MedicationResponse(
            id=str(medication.id),
            name=medication.name,
            dosage=medication.dosage,
            frequency=medication.frequency,
            duration=medication.duration,
            instructions=medication.instructions,
        )
        for medication in medications
    ]


@router.get("/reminders", response_model=list[ReminderResponse])
def list_reminders(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> list[ReminderResponse]:
    user = _require_user(credentials, db)
    reminders = db.scalars(
        select(Reminder)
        .where(Reminder.user_id == user.id, Reminder.deleted_at.is_(None))
        .order_by(Reminder.time_of_day)
    ).all()
    return [_reminder_response(reminder) for reminder in reminders]


@router.post("/{medication_id}/reminders", response_model=ReminderResponse, status_code=201)
def create_reminder(
    medication_id: UUID,
    payload: ReminderCreateRequest,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> ReminderResponse:
    user = _require_user(credentials, db)
    medication = db.scalar(
        select(Medication).where(
            Medication.id == medication_id,
            Medication.user_id == user.id,
            Medication.deleted_at.is_(None),
        )
    )
    if medication is None:
        raise HTTPException(status_code=404, detail="Medication not found")

    if any(day < 1 or day > 7 for day in payload.repeat_days):
        raise HTTPException(status_code=422, detail="repeat_days must contain values from 1 to 7")

    reminder = Reminder(
        user_id=user.id,
        medication_id=medication.id,
        time_of_day=payload.time_of_day,
        timezone=payload.timezone,
        repeat_days=payload.repeat_days,
        is_enabled=payload.is_enabled,
        start_date=payload.start_date,
        end_date=payload.end_date,
    )
    db.add(reminder)
    db.commit()
    db.refresh(reminder)
    return _reminder_response(reminder)


def _reminder_response(reminder: Reminder) -> ReminderResponse:
    return ReminderResponse(
        id=str(reminder.id),
        medication_id=str(reminder.medication_id),
        time_of_day=reminder.time_of_day,
        timezone=reminder.timezone,
        repeat_days=reminder.repeat_days,
        is_enabled=reminder.is_enabled,
        start_date=reminder.start_date,
        end_date=reminder.end_date,
    )


@router.patch("/reminders/{reminder_id}", response_model=ReminderResponse)
def update_reminder(
    reminder_id: UUID,
    payload: ReminderUpdateRequest,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> ReminderResponse:
    user = _require_user(credentials, db)
    reminder = db.scalar(
        select(Reminder).where(
            Reminder.id == reminder_id,
            Reminder.user_id == user.id,
            Reminder.deleted_at.is_(None),
        )
    )
    if reminder is None:
        raise HTTPException(status_code=404, detail="Reminder not found")

    changes = payload.model_dump(exclude_unset=True)
    if "repeat_days" in changes:
        repeat_days = changes["repeat_days"]
        if any(day < 1 or day > 7 for day in repeat_days):
            raise HTTPException(status_code=422, detail="repeat_days must contain values from 1 to 7")

    for field_name, value in changes.items():
        setattr(reminder, field_name, value)

    db.commit()
    db.refresh(reminder)
    return _reminder_response(reminder)


@router.delete("/reminders/{reminder_id}", status_code=204)
def delete_reminder(
    reminder_id: UUID,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> None:
    user = _require_user(credentials, db)
    reminder = db.scalar(
        select(Reminder).where(
            Reminder.id == reminder_id,
            Reminder.user_id == user.id,
            Reminder.deleted_at.is_(None),
        )
    )
    if reminder is None:
        raise HTTPException(status_code=404, detail="Reminder not found")

    reminder.deleted_at = datetime.now(UTC)
    db.commit()
