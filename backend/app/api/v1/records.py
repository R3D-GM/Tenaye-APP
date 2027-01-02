from datetime import UTC, datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.db.session import get_db
from app.models.explanation import Explanation
from app.models.medication import Medication
from app.models.profile import HealthProfile
from app.models.record import ExtractedRecord
from app.schemas.record import ConfirmRecordRequest, ExtractedRecordResponse
from app.services.auth import get_active_user
from app.services.gemini import GeminiUnavailableError, explain_confirmed_record
from app.services.retrieval import index_confirmed_record_background

router = APIRouter(prefix="/records", tags=["records"])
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


def _response(record: ExtractedRecord) -> ExtractedRecordResponse:
    return ExtractedRecordResponse(
        id=str(record.id),
        document_id=str(record.document_id),
        status=record.status,
        document_type=record.document_type,
        raw_json=record.raw_json,
        confirmed_json=record.confirmed_json,
        schema_version=record.schema_version,
        hospital_name=record.hospital_name,
        diagnosis_date=record.diagnosis_date,
        confirmed_at=record.confirmed_at,
        rejected_at=record.rejected_at,
    )


@router.get("/by-document/{document_id}", response_model=ExtractedRecordResponse)
def get_record_by_document(
    document_id: UUID,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> ExtractedRecordResponse:
    user = _require_user(credentials, db)
    record = db.scalar(
        select(ExtractedRecord).where(
            ExtractedRecord.document_id == document_id,
            ExtractedRecord.user_id == user.id,
            ExtractedRecord.deleted_at.is_(None),
        )
    )
    if record is None:
        raise HTTPException(status_code=404, detail="Extracted record not found")
    return _response(record)


@router.get("/{record_id}", response_model=ExtractedRecordResponse)
def get_record(
    record_id: UUID,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> ExtractedRecordResponse:
    user = _require_user(credentials, db)
    record = db.scalar(
        select(ExtractedRecord).where(
            ExtractedRecord.id == record_id,
            ExtractedRecord.user_id == user.id,
            ExtractedRecord.deleted_at.is_(None),
        )
    )
    if record is None:
        raise HTTPException(status_code=404, detail="Record not found")
    return _response(record)


@router.patch("/{record_id}/confirm", response_model=ExtractedRecordResponse)
def confirm_record(
    record_id: UUID,
    payload: ConfirmRecordRequest,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
    background_tasks: BackgroundTasks,
) -> ExtractedRecordResponse:
    user = _require_user(credentials, db)
    record = db.scalar(
        select(ExtractedRecord).where(
            ExtractedRecord.id == record_id,
            ExtractedRecord.user_id == user.id,
            ExtractedRecord.deleted_at.is_(None),
        )
    )
    if record is None:
        raise HTTPException(status_code=404, detail="Record not found")
    if record.status != "pending_review":
        raise HTTPException(status_code=409, detail="Record is no longer pending review")

    record.confirmed_json = payload.confirmed_json
    record.confirmed_at = datetime.now(UTC)
    record.status = "confirmed"
    record.hospital_name = payload.confirmed_json.get("hospital_name")

    if record.document_type == "prescription":
        db.execute(delete(Medication).where(Medication.record_id == record.id))
        medications = payload.confirmed_json.get("medications", [])
        if not isinstance(medications, list):
            db.rollback()
            raise HTTPException(status_code=422, detail="medications must be a list")

        for medication in medications:
            if not isinstance(medication, dict):
                db.rollback()
                raise HTTPException(status_code=422, detail="Invalid medication entry")
            name = medication.get("name")
            if not isinstance(name, str) or not name.strip():
                db.rollback()
                raise HTTPException(status_code=422, detail="Medication name is required")
            db.add(
                Medication(
                    user_id=user.id,
                    record_id=record.id,
                    name=name.strip(),
                    dosage=medication.get("dosage"),
                    frequency=medication.get("frequency"),
                    duration=medication.get("duration"),
                    instructions=medication.get("instructions"),
                )
            )

    conditions_raw = payload.confirmed_json.get("conditions", [])
    if conditions_raw is not None:
        if not isinstance(conditions_raw, list):
            db.rollback()
            raise HTTPException(status_code=422, detail="conditions must be a list")
        new_conditions = [
            item.strip()
            for item in conditions_raw
            if isinstance(item, str) and item.strip()
        ]
        if new_conditions:
            profile = db.scalar(
                select(HealthProfile).where(
                    HealthProfile.user_id == user.id,
                    HealthProfile.deleted_at.is_(None),
                )
            )
            if profile is None:
                profile = HealthProfile(user_id=user.id, conditions=[])
                db.add(profile)
            existing = list(profile.conditions or [])
            seen = {c.strip().lower() for c in existing if isinstance(c, str)}
            for condition in new_conditions:
                key = condition.lower()
                if key not in seen:
                    existing.append(condition)
                    seen.add(key)
            profile.conditions = existing

    db.commit()
    db.refresh(record)
    background_tasks.add_task(index_confirmed_record_background, record.id)
    return _response(record)


@router.get("/{record_id}/explanation")
def get_explanation(
    record_id: UUID,
    language: str,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> dict[str, str]:
    user = _require_user(credentials, db)
    if language not in {"en", "am"}:
        raise HTTPException(status_code=422, detail="language must be 'en' or 'am'")

    record = db.scalar(
        select(ExtractedRecord).where(
            ExtractedRecord.id == record_id,
            ExtractedRecord.user_id == user.id,
            ExtractedRecord.deleted_at.is_(None),
        )
    )
    if record is None:
        raise HTTPException(status_code=404, detail="Record not found")
    if record.status != "confirmed" or record.confirmed_json is None:
        raise HTTPException(status_code=409, detail="Explanation is only available for confirmed records")

    explanation = db.scalar(
        select(Explanation).where(
            Explanation.record_id == record.id,
            Explanation.user_id == user.id,
            Explanation.language == language,
        )
    )
    if explanation is None:
        try:
            text = explain_confirmed_record(record.confirmed_json, language)
        except GeminiUnavailableError as error:
            raise HTTPException(status_code=503, detail="ai_service_unavailable") from error

        settings = get_settings()
        explanation = Explanation(
            user_id=user.id,
            record_id=record.id,
            language=language,
            text=text,
            model=settings.gemini_model,
        )
        db.add(explanation)
        db.commit()

    return {"language": language, "text": explanation.text}


@router.patch("/{record_id}/reject", response_model=ExtractedRecordResponse)
def reject_record(
    record_id: UUID,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> ExtractedRecordResponse:
    user = _require_user(credentials, db)
    record = db.scalar(
        select(ExtractedRecord).where(
            ExtractedRecord.id == record_id,
            ExtractedRecord.user_id == user.id,
            ExtractedRecord.deleted_at.is_(None),
        )
    )
    if record is None:
        raise HTTPException(status_code=404, detail="Record not found")
    if record.status != "pending_review":
        raise HTTPException(status_code=409, detail="Record is no longer pending review")

    record.status = "rejected"
    record.rejected_at = datetime.now(UTC)
    record.confirmed_json = None
    db.commit()
    db.refresh(record)
    return _response(record)