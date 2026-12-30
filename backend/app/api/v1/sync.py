from datetime import UTC, datetime
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.models.document import Document
from app.models.medication import Medication
from app.models.profile import HealthProfile
from app.models.record import ExtractedRecord
from app.models.reminder import Reminder
from app.schemas.profile import ProfileResponse
from app.schemas.sync import (
    SyncDocumentItem,
    SyncMedicationItem,
    SyncPullResponse,
    SyncRecordItem,
    SyncReminderItem,
)
from app.services.auth import get_active_user

router = APIRouter(prefix="/sync", tags=["sync"])
_bearer_scheme = HTTPBearer(auto_error=False)
DatabaseSession = Annotated[Session, Depends(get_db)]


def _require_user(
    credentials: HTTPAuthorizationCredentials | None,
    db: Session,
):
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Not authenticated",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return get_active_user(db, credentials.credentials)


@router.get("/pull", response_model=SyncPullResponse)
def pull_sync(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
    since: Annotated[datetime | None, Query()] = None,
) -> SyncPullResponse:
    user = _require_user(credentials, db)
    server_time = datetime.now(UTC)

    profile_query = select(HealthProfile).where(
        HealthProfile.user_id == user.id,
        HealthProfile.deleted_at.is_(None),
    )
    if since is not None:
        profile_query = profile_query.where(HealthProfile.updated_at >= since)
    profile = db.scalar(profile_query)
    profile_payload = (
        ProfileResponse(
            id=str(profile.id),
            date_of_birth=profile.date_of_birth,
            gender=profile.gender,
            height_cm=profile.height_cm,
            weight_kg=profile.weight_kg,
            blood_type=profile.blood_type,
            allergies=profile.allergies,
            conditions=profile.conditions,
            emergency_contact_name=profile.emergency_contact_name,
            emergency_contact_phone=profile.emergency_contact_phone,
            emergency_contact_relation=profile.emergency_contact_relation,
        )
        if profile is not None
        else None
    )

    doc_query = select(Document).where(Document.user_id == user.id)
    rec_query = select(ExtractedRecord).where(ExtractedRecord.user_id == user.id)
    med_query = select(Medication).where(Medication.user_id == user.id)
    rem_query = select(Reminder).where(Reminder.user_id == user.id)

    if since is not None:
        doc_query = doc_query.where(Document.updated_at >= since)
        rec_query = rec_query.where(ExtractedRecord.updated_at >= since)
        med_query = med_query.where(Medication.updated_at >= since)
        rem_query = rem_query.where(Reminder.updated_at >= since)
    else:
        doc_query = doc_query.where(Document.deleted_at.is_(None))
        rec_query = rec_query.where(ExtractedRecord.deleted_at.is_(None))
        med_query = med_query.where(Medication.deleted_at.is_(None))
        rem_query = rem_query.where(Reminder.deleted_at.is_(None))

    documents = db.scalars(doc_query.order_by(Document.created_at.desc())).all()
    records = db.scalars(rec_query).all()
    medications = db.scalars(med_query.order_by(Medication.created_at.desc())).all()
    reminders = db.scalars(rem_query.order_by(Reminder.time_of_day)).all()

    return SyncPullResponse(
        server_time=server_time,
        profile=profile_payload,
        documents=[
            SyncDocumentItem(
                id=str(doc.id),
                original_filename=doc.original_filename,
                mime_type=doc.mime_type,
                size_bytes=doc.size_bytes,
                document_type=doc.document_type,
                status=doc.status,
                created_at=doc.created_at,
                updated_at=doc.updated_at,
                deleted_at=doc.deleted_at,
            )
            for doc in documents
        ],
        records=[
            SyncRecordItem(
                id=str(rec.id),
                document_id=str(rec.document_id),
                status=rec.status,
                document_type=rec.document_type,
                raw_json=rec.raw_json,
                confirmed_json=rec.confirmed_json,
                schema_version=rec.schema_version,
                hospital_name=rec.hospital_name,
                diagnosis_date=rec.diagnosis_date,
                confirmed_at=rec.confirmed_at,
                rejected_at=rec.rejected_at,
                updated_at=rec.updated_at,
                deleted_at=rec.deleted_at,
            )
            for rec in records
        ],
        medications=[
            SyncMedicationItem(
                id=str(med.id),
                record_id=str(med.record_id),
                name=med.name,
                dosage=med.dosage,
                frequency=med.frequency,
                duration=med.duration,
                instructions=med.instructions,
                updated_at=med.updated_at,
                deleted_at=med.deleted_at,
            )
            for med in medications
        ],
        reminders=[
            SyncReminderItem(
                id=str(rem.id),
                medication_id=str(rem.medication_id),
                time_of_day=rem.time_of_day,
                timezone=rem.timezone,
                repeat_days=rem.repeat_days,
                is_enabled=rem.is_enabled,
                start_date=rem.start_date,
                end_date=rem.end_date,
                updated_at=rem.updated_at,
                deleted_at=rem.deleted_at,
            )
            for rem in reminders
        ],
    )
