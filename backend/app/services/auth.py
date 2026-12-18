from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from secrets import token_urlsafe
from uuid import UUID, uuid4

import jwt
from fastapi import HTTPException, status
from jwt import InvalidTokenError
from pwdlib import PasswordHash
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models.auth import AuthSession, User

_password_hasher = PasswordHash.recommended()
_dummy_password_hash = _password_hasher.hash(token_urlsafe(32))


@dataclass(frozen=True)
class IssuedTokens:
    access_token: str
    refresh_token: str
    expires_in: int


def _jwt_secret() -> str:
    secret = get_settings().jwt_secret_key
    if secret is None:
        raise RuntimeError("JWT_SECRET_KEY must be configured before using authentication")
    return secret.get_secret_value()


def _unauthorized() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid email or password",
        headers={"WWW-Authenticate": "Bearer"},
    )


def _hash_refresh_token(token: str) -> str:
    return sha256(token.encode("utf-8")).hexdigest()


def _create_access_token(user_id: UUID, session_id: UUID, now: datetime) -> tuple[str, int]:
    settings = get_settings()
    expires_at = now + timedelta(minutes=settings.access_token_expire_minutes)
    claims = {
        "sub": str(user_id),
        "sid": str(session_id),
        "jti": uuid4().hex,
        "typ": "access",
        "iat": now,
        "exp": expires_at,
        "iss": settings.jwt_issuer,
        "aud": settings.jwt_audience,
    }
    token = jwt.encode(claims, _jwt_secret(), algorithm="HS256")
    return token, settings.access_token_expire_minutes * 60


def _issue_tokens(
    db: Session,
    user: User,
    auth_session: AuthSession | None = None,
) -> IssuedTokens:
    now = datetime.now(UTC)
    refresh_token = token_urlsafe(48)
    refresh_expires_at = now + timedelta(days=get_settings().refresh_token_expire_days)

    if auth_session is None:
        auth_session = AuthSession(
            user_id=user.id,
            refresh_token_hash=_hash_refresh_token(refresh_token),
            expires_at=refresh_expires_at,
        )
        db.add(auth_session)
    else:
        auth_session.refresh_token_hash = _hash_refresh_token(refresh_token)
        auth_session.expires_at = refresh_expires_at
        auth_session.revoked_at = None

    db.flush()
    access_token, expires_in = _create_access_token(user.id, auth_session.id, now)
    db.commit()
    return IssuedTokens(access_token, refresh_token, expires_in)


def register_user(
    db: Session,
    full_name: str,
    email: str,
    password: str,
) -> tuple[User, IssuedTokens]:
    normalized_email = str(email).strip().lower()
    existing_user = db.scalar(select(User.id).where(User.email == normalized_email))
    if existing_user is not None:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Account already exists")

    user = User(
        email=normalized_email,
        password_hash=_password_hasher.hash(password),
        full_name=full_name,
    )
    db.add(user)
    try:
        db.flush()
    except IntegrityError as error:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Account already exists",
        ) from error

    return user, _issue_tokens(db, user)


def login_user(db: Session, email: str, password: str) -> IssuedTokens:
    normalized_email = str(email).strip().lower()
    user = db.scalar(select(User).where(User.email == normalized_email))
    stored_hash = user.password_hash if user is not None else _dummy_password_hash
    password_matches = _password_hasher.verify(password, stored_hash)

    if user is None or not password_matches or not user.is_active:
        raise _unauthorized()

    return _issue_tokens(db, user)


def refresh_tokens(db: Session, refresh_token: str) -> IssuedTokens:
    now = datetime.now(UTC)
    auth_session = db.scalar(
        select(AuthSession)
        .where(AuthSession.refresh_token_hash == _hash_refresh_token(refresh_token))
        .with_for_update()
    )
    if (
        auth_session is None
        or auth_session.revoked_at is not None
        or auth_session.expires_at <= now
    ):
        raise _unauthorized()

    user = db.get(User, auth_session.user_id)
    if user is None or not user.is_active:
        raise _unauthorized()

    return _issue_tokens(db, user, auth_session)


def logout_user(db: Session, refresh_token: str) -> None:
    auth_session = db.scalar(
        select(AuthSession)
        .where(AuthSession.refresh_token_hash == _hash_refresh_token(refresh_token))
        .with_for_update()
    )
    if auth_session is None or auth_session.revoked_at is not None:
        db.rollback()
        return

    auth_session.revoked_at = datetime.now(UTC)
    db.commit()


def get_active_user(db: Session, access_token: str) -> User:
    settings = get_settings()
    try:
        claims = jwt.decode(
            access_token,
            _jwt_secret(),
            algorithms=["HS256"],
            issuer=settings.jwt_issuer,
            audience=settings.jwt_audience,
        )
        if claims.get("typ") != "access":
            raise InvalidTokenError("Wrong token type")
        user_id = UUID(claims["sub"])
        session_id = UUID(claims["sid"])
    except (InvalidTokenError, KeyError, TypeError, ValueError) as error:
        raise _unauthorized() from error

    now = datetime.now(UTC)
    auth_session = db.scalar(
        select(AuthSession).where(
            AuthSession.id == session_id,
            AuthSession.user_id == user_id,
            AuthSession.revoked_at.is_(None),
            AuthSession.expires_at > now,
        )
    )
    user = db.get(User, user_id)
    if auth_session is None or user is None or not user.is_active:
        raise _unauthorized()
    return user