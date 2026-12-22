from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Response, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.schemas.auth import (
    ForgotPasswordRequest,
    LoginRequest,
    RefreshRequest,
    RegisterRequest,
    ResetPasswordRequest,
    TokenResponse,
    UserResponse,
)
from app.services.auth import (
    get_active_user,
    login_user,
    logout_user,
    refresh_tokens,
    register_user,
    request_password_reset,
    reset_password_with_code,
)

router = APIRouter(prefix="/auth", tags=["auth"])
_bearer_scheme = HTTPBearer(auto_error=False)
DatabaseSession = Annotated[Session, Depends(get_db)]


def _token_response(tokens) -> TokenResponse:
    return TokenResponse(
        access_token=tokens.access_token,
        refresh_token=tokens.refresh_token,
        expires_in=tokens.expires_in,
    )


@router.post("/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED)
def register(payload: RegisterRequest, db: DatabaseSession) -> TokenResponse:
    _, tokens = register_user(
        db,
        full_name=payload.full_name,
        email=str(payload.email),
        password=payload.password.get_secret_value(),
    )
    return _token_response(tokens)


@router.post("/login", response_model=TokenResponse)
def login(payload: LoginRequest, db: DatabaseSession) -> TokenResponse:
    tokens = login_user(
        db,
        email=str(payload.email),
        password=payload.password.get_secret_value(),
    )
    return _token_response(tokens)


@router.post("/refresh", response_model=TokenResponse)
def refresh(payload: RefreshRequest, db: DatabaseSession) -> TokenResponse:
    tokens = refresh_tokens(db, payload.refresh_token.get_secret_value())
    return _token_response(tokens)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
def logout(payload: RefreshRequest, db: DatabaseSession) -> Response:
    logout_user(db, payload.refresh_token.get_secret_value())
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/me", response_model=UserResponse)
def current_user(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> UserResponse:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Not authenticated",
            headers={"WWW-Authenticate": "Bearer"},
        )
    user = get_active_user(db, credentials.credentials)
    return UserResponse(id=str(user.id), email=user.email, full_name=user.full_name)


@router.post("/forgot-password")
def forgot_password(payload: ForgotPasswordRequest, db: DatabaseSession) -> dict[str, str]:
    request_password_reset(db, str(payload.email))
    return {"message": "If an account exists for that email, a reset code has been sent."}


@router.post("/reset-password")
def reset_password(payload: ResetPasswordRequest, db: DatabaseSession) -> dict[str, str]:
    reset_password_with_code(
        db,
        email=str(payload.email),
        code=payload.code,
        new_password=payload.new_password.get_secret_value(),
    )
    return {"message": "Password updated. You can now sign in."}