import base64
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Response, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.models.medication import Medication
from app.models.profile import HealthProfile
from app.models.record import ExtractedRecord
from app.schemas.assistant import (
    AssistantAskRequest,
    AssistantAskResponse,
    AssistantSpeakRequest,
    HealthTipItem,
    HealthTipsResponse,
)
from app.services.auth import get_active_user
from app.services.gemini import (
    GeminiUnavailableError,
    answer_health_question,
    generate_health_tips,
    synthesize_speech_wav,
)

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

    if not payload.question.strip() and not payload.audio_base64 and not payload.image_base64:
        raise HTTPException(
            status_code=422,
            detail="Provide a question, image, or audio message.",
        )

    try:
        answer, transcript, include_disclaimer = answer_health_question(
            question=payload.question,
            profile=profile_data,
            confirmed_records=confirmed_records,
            medications=medications,
            language=payload.language,
            image_base64=payload.image_base64,
            image_mime_type=payload.image_mime_type,
            audio_base64=payload.audio_base64,
            audio_mime_type=payload.audio_mime_type,
            history=[item.model_dump() for item in payload.history],
        )
    except GeminiUnavailableError as error:
        raise HTTPException(status_code=503, detail="ai_service_unavailable") from error

    disclaimer = None
    if include_disclaimer:
        has_amharic = any("\u1200" <= ch <= "\u137f" for ch in answer)
        disclaimer = (
            _DISCLAIMER_AM
            if (payload.language == "am" or has_amharic)
            else _DISCLAIMER_EN
        )
    audio_base64: str | None = None
    if payload.speak:
        try:
            wav_bytes = synthesize_speech_wav(answer)
            audio_base64 = base64.b64encode(wav_bytes).decode("ascii")
        except GeminiUnavailableError:
            audio_base64 = None

    return AssistantAskResponse(
        answer=answer,
        transcript=transcript,
        disclaimer=disclaimer,
        audio_base64=audio_base64,
    )


@router.post("/speak")
def speak_assistant(
    payload: AssistantSpeakRequest,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> Response:
    _require_user(credentials, db)
    try:
        wav_bytes = synthesize_speech_wav(payload.text)
    except GeminiUnavailableError as error:
        raise HTTPException(status_code=503, detail="ai_tts_unavailable") from error
    return Response(content=wav_bytes, media_type="audio/wav")


_FALLBACK_TIPS = [
    {
        "category": "Medication Safety",
        "title": "Finish Your Full Course",
        "body": "Finish the full course of antibiotics even if you feel better, unless your doctor tells you to stop.",
    },
    {
        "category": "Emergency Ready",
        "title": "Keep Allergies Updated",
        "body": "Keep your medicines and allergies updated in your Health Profile so your Emergency Card is ready for any visit.",
    },
    {
        "category": "Daily Routine",
        "title": "Pair Doses With Habits",
        "body": "Taking your medicine at the same time each day—like after breakfast or brushing—makes it easier to remember.",
    },
    {
        "category": "Storage",
        "title": "Store Medicines Safely",
        "body": "Keep most medicines in a cool, dry place away from steamy bathrooms and direct sunlight.",
    },
]


@router.get("/tips", response_model=HealthTipsResponse)
def get_health_tips(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> HealthTipsResponse:
    user = _require_user(credentials, db)

    profile = db.scalar(
        select(HealthProfile).where(
            HealthProfile.user_id == user.id,
            HealthProfile.deleted_at.is_(None),
        )
    )
    profile_data = (
        {
            "allergies": profile.allergies,
            "conditions": profile.conditions,
        }
        if profile is not None
        else None
    )
    meds = db.scalars(
        select(Medication).where(
            Medication.user_id == user.id,
            Medication.deleted_at.is_(None),
        )
    ).all()
    medications = [
        {"name": med.name, "frequency": med.frequency, "duration": med.duration}
        for med in meds
    ]

    try:
        tips = generate_health_tips(profile=profile_data, medications=medications)
        return HealthTipsResponse(
            tips=[HealthTipItem(**item) for item in tips],
            source="ai",
        )
    except GeminiUnavailableError:
        return HealthTipsResponse(
            tips=[HealthTipItem(**item) for item in _FALLBACK_TIPS],
            source="curated",
        )
