from collections.abc import Iterator
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.session import get_engine
from app.main import app
from app.models.auth import User

_PASSWORD = "correct horse battery staple"


@pytest.fixture
def client() -> Iterator[TestClient]:
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture
def email() -> Iterator[str]:
    test_email = f"auth-{uuid4().hex}@example.com"
    yield test_email

    with Session(get_engine()) as db:
        user = db.scalar(select(User).where(User.email == test_email))
        if user is not None:
            db.delete(user)
            db.commit()


def _register(client: TestClient, email: str) -> dict[str, str]:
    response = client.post(
        "/api/v1/auth/register",
        json={"full_name": "Test User", "email": email, "password": _PASSWORD},
    )
    assert response.status_code == 201
    return response.json()


def test_register_and_get_current_user(client: TestClient, email: str) -> None:
    tokens = _register(client, email)
    response = client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {tokens['access_token']}"},
    )

    assert response.status_code == 200
    assert response.json() == {
        "id": response.json()["id"],
        "email": email,
        "full_name": "Test User",
    }
    assert "password_hash" not in response.json()


def test_login_returns_tokens(client: TestClient, email: str) -> None:
    _register(client, email)
    response = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": _PASSWORD},
    )

    assert response.status_code == 200
    assert response.json()["access_token"]
    assert response.json()["refresh_token"]


def test_register_normalizes_email_and_rejects_duplicate(
    client: TestClient,
    email: str,
) -> None:
    first = _register(client, email.upper())
    duplicate = client.post(
        "/api/v1/auth/register",
        json={"full_name": "Another User", "email": email, "password": _PASSWORD},
    )

    assert first["access_token"]
    assert duplicate.status_code == 409


def test_login_uses_generic_error_for_invalid_credentials(
    client: TestClient,
    email: str,
) -> None:
    _register(client, email)
    response = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": "incorrect password"},
    )

    assert response.status_code == 401
    assert response.json()["detail"] == "Invalid email or password"


def test_refresh_rotates_token_and_logout_revokes_session(
    client: TestClient,
    email: str,
) -> None:
    tokens = _register(client, email)
    refreshed = client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": tokens["refresh_token"]},
    )

    assert refreshed.status_code == 200
    rotated_tokens = refreshed.json()
    assert rotated_tokens["refresh_token"] != tokens["refresh_token"]

    reused = client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": tokens["refresh_token"]},
    )
    assert reused.status_code == 401

    logout = client.post(
        "/api/v1/auth/logout",
        json={"refresh_token": rotated_tokens["refresh_token"]},
    )
    assert logout.status_code == 204

    current_user = client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {rotated_tokens['access_token']}"},
    )
    assert current_user.status_code == 401