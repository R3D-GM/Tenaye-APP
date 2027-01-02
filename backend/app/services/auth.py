from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from secrets import randbelow, token_urlsafe
from uuid import UUID, uuid4

import jwt
from fastapi import HTTPException, status
from jwt import InvalidTokenError
from pwdlib import PasswordHash
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models.auth import AuthSession, PasswordResetToken, User
from app.services.email import send_password_reset_email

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


def _hash_reset_code(user_id: UUID, code: str) -> str:
    return sha256(f"{user_id}:{code}".encode()).hexdigest()


def request_password_reset(db: Session, email: str) -> None:
    normalized_email = str(email).strip().lower()
    user = db.scalar(select(User).where(User.email == normalized_email))
    if user is None or not user.is_active:
        return

    now = datetime.now(UTC)
    code = f"{randbelow(1_000_000):06d}"
    expires_at = now + timedelta(minutes=get_settings().password_reset_expire_minutes)

    existing_tokens = db.scalars(
        select(PasswordResetToken).where(
            PasswordResetToken.user_id == user.id,
            PasswordResetToken.used_at.is_(None),
        )
    ).all()
    for token in existing_tokens:
        token.used_at = now

    db.add(
        PasswordResetToken(
            user_id=user.id,
            code_hash=_hash_reset_code(user.id, code),
            expires_at=expires_at,
        )
    )
    db.commit()
    send_password_reset_email(user.email, code)


def reset_password_with_code(
    db: Session,
    email: str,
    code: str,
    new_password: str,
) -> None:
    normalized_email = str(email).strip().lower()
    user = db.scalar(select(User).where(User.email == normalized_email))
    if user is None or not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid or expired reset code",
        )

    now = datetime.now(UTC)
    expected_hash = _hash_reset_code(user.id, code.strip())
    reset_token = db.scalar(
        select(PasswordResetToken)
        .where(
            PasswordResetToken.user_id == user.id,
            PasswordResetToken.code_hash == expected_hash,
            PasswordResetToken.used_at.is_(None),
            PasswordResetToken.expires_at > now,
        )
        .order_by(PasswordResetToken.created_at.desc())
    )
    if reset_token is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid or expired reset code",
        )

    user.password_hash = _password_hasher.hash(new_password)
    reset_token.used_at = now

    active_sessions = db.scalars(
        select(AuthSession).where(
            AuthSession.user_id == user.id,
            AuthSession.revoked_at.is_(None),
        )
    ).all()
    for session in active_sessions:
        session.revoked_at = now

    db.commit()


def change_user_password(
    db: Session,
    user: User,
    current_password: str,
    new_password: str,
) -> None:
    if not _password_hasher.verify(current_password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Current password is incorrect",
        )
    user.password_hash = _password_hasher.hash(new_password)
    db.commit()


def delete_user_account(db: Session, user: User) -> None:
    db.delete(user)
    db.commit()



def request_email_verification(db: Session, email: str) -> None:
    from app.models.auth import EmailVerificationToken
    from app.services.email import send_verification_email

    normalized_email = str(email).strip().lower()
    user = db.scalar(select(User).where(User.email == normalized_email))
    if user is None or not user.is_active or user.is_verified:
        return

    now = datetime.now(UTC)
    code = f"{randbelow(1_000_000):06d}"
    expires_at = now + timedelta(minutes=get_settings().password_reset_expire_minutes)

    existing_tokens = db.scalars(
        select(EmailVerificationToken).where(
            EmailVerificationToken.user_id == user.id,
            EmailVerificationToken.used_at.is_(None),
        )
    ).all()
    for token in existing_tokens:
        token.used_at = now

    db.add(
        EmailVerificationToken(
            user_id=user.id,
            token_hash=_hash_reset_code(user.id, code),
            expires_at=expires_at,
        )
    )
    db.commit()
    send_verification_email(user.email, code)


def verify_email_with_code(db: Session, email: str, code: str) -> None:
    from app.models.auth import EmailVerificationToken

    normalized_email = str(email).strip().lower()
    user = db.scalar(select(User).where(User.email == normalized_email))
    if user is None or not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid or expired verification code",
        )

    if user.is_verified:
        return

    now = datetime.now(UTC)
    expected_hash = _hash_reset_code(user.id, code.strip())
    token = db.scalar(
        select(EmailVerificationToken)
        .where(
            EmailVerificationToken.user_id == user.id,
            EmailVerificationToken.token_hash == expected_hash,
            EmailVerificationToken.used_at.is_(None),
            EmailVerificationToken.expires_at > now,
        )
        .order_by(EmailVerificationToken.created_at.desc())
    )
    if token is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid or expired verification code",
        )

    token.used_at = now
    user.is_verified = True
    db.commit()
