from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.models.profile import HealthProfile
from app.schemas.profile import ProfileResponse, ProfileUpdateRequest
from app.services.auth import get_active_user

router = APIRouter(prefix="/profile", tags=["profile"])
_bearer_scheme = HTTPBearer(auto_error=False)
DatabaseSession = Annotated[Session, Depends(get_db)]


def _response(profile: HealthProfile) -> ProfileResponse:
    return ProfileResponse(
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


@router.get("", response_model=ProfileResponse)
def get_profile(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> ProfileResponse:
    user = _require_user(credentials, db)
    profile = db.scalar(
        select(HealthProfile).where(
            HealthProfile.user_id == user.id,
            HealthProfile.deleted_at.is_(None),
        )
    )
    if profile is None:
        profile = HealthProfile(user_id=user.id)
        db.add(profile)
        db.commit()
        db.refresh(profile)
    return _response(profile)


@router.put("", response_model=ProfileResponse)
def update_profile(
    payload: ProfileUpdateRequest,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> ProfileResponse:
    user = _require_user(credentials, db)
    profile = db.scalar(
        select(HealthProfile).where(
            HealthProfile.user_id == user.id,
            HealthProfile.deleted_at.is_(None),
        )
    )
    if profile is None:
        profile = HealthProfile(user_id=user.id)
        db.add(profile)

    for field_name, value in payload.model_dump(exclude_unset=True).items():
        setattr(profile, field_name, value)

    db.commit()
    db.refresh(profile)
    return _response(profile)
