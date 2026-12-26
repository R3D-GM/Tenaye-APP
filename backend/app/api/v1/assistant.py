from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.models.medication import Medication
from app.models.profile import HealthProfile
from app.models.record import ExtractedRecord
from app.schemas.assistant import AssistantAskRequest, AssistantAskResponse
from app.services.auth import get_active_user
from app.services.gemini import GeminiUnavailableError, answer_health_question

router = APIRouter(prefix="/assistant", tags=["assistant"])
_bearer_scheme = HTTPBearer(auto_error=False)
DatabaseSession = Annotated[Session, Depends(get_db)]

_DISCLAIMER_EN = (
    "This is general information based on your confirmed records, not medical advice. "
    "Always confirm with a qualified doctor or pharmacist."
)
_DISCLAIMER_AM = (
    "ይህ በተረጋገጡ መዝገቦችዎ ላይ የተመሰረተ አጠቃላይ መረጃ እንጂ የሕክምና ምክር አይደለም። "
    "ሁልጊዜ ከሐኪም ወይም ከፋርማሲስት ጋር ያረጋግጡ።"
)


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


@router.post("/ask", response_model=AssistantAskResponse)
def ask_assistant(
    payload: AssistantAskRequest,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> AssistantAskResponse:
    user = _require_user(credentials, db)

    profile = db.scalar(
        select(HealthProfile).where(
            HealthProfile.user_id == user.id,
            HealthProfile.deleted_at.is_(None),
        )
    )
    profile_data = (
        {
            "blood_type": profile.blood_type,
            "allergies": profile.allergies,
            "conditions": profile.conditions,
            "gender": profile.gender,
            "date_of_birth": profile.date_of_birth.isoformat()
            if profile.date_of_birth is not None
            else None,
        }
        if profile is not None
        else None
    )

    records = db.scalars(
        select(ExtractedRecord).where(
            ExtractedRecord.user_id == user.id,
            ExtractedRecord.status == "confirmed",
            ExtractedRecord.deleted_at.is_(None),
        )
    ).all()
    confirmed_records = [
        {
            "hospital_name": rec.hospital_name,
            "confirmed_at": rec.confirmed_at.isoformat()
            if rec.confirmed_at is not None
            else None,
            "data": rec.confirmed_json,
        }
        for rec in records
        if rec.confirmed_json is not None
    ]

    meds = db.scalars(
        select(Medication).where(
            Medication.user_id == user.id,
            Medication.deleted_at.is_(None),
        )
    ).all()
    medications = [
        {
            "name": med.name,
            "dosage": med.dosage,
            "frequency": med.frequency,
            "duration": med.duration,
            "instructions": med.instructions,
        }
        for med in meds
    ]

    try:
        answer = answer_health_question(
            question=payload.question,
            profile=profile_data,
            confirmed_records=confirmed_records,
            medications=medications,
            language=payload.language,
        )
    except GeminiUnavailableError as error:
        raise HTTPException(status_code=503, detail="ai_service_unavailable") from error

    disclaimer = _DISCLAIMER_AM if payload.language == "am" else _DISCLAIMER_EN
    return AssistantAskResponse(answer=answer, disclaimer=disclaimer)
