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
def profile_account(client: TestClient) -> Iterator[tuple[TestClient, str, dict[str, str]]]:
    email = f"profile-{uuid4().hex}@example.com"
    registered = client.post(
        "/api/v1/auth/register",
        json={"full_name": "Profile Test", "email": email, "password": _PASSWORD},
    )
    assert registered.status_code == 201
    tokens = registered.json()

    yield client, email, tokens

    with Session(get_engine()) as db:
        user = db.scalar(select(User).where(User.email == email))
        if user is not None:
            db.delete(user)
            db.commit()


def test_profile_requires_authentication(client: TestClient) -> None:
    assert client.get("/api/v1/profile").status_code == 401


def test_create_and_update_profile(
    profile_account: tuple[TestClient, str, dict[str, str]],
) -> None:
    client, _, tokens = profile_account
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}

    created = client.get("/api/v1/profile", headers=headers)
    assert created.status_code == 200

    updated = client.put(
        "/api/v1/profile",
        headers=headers,
        json={
            "date_of_birth": "1995-06-12",
            "gender": "female",
            "height_cm": "165.5",
            "weight_kg": "61.2",
            "blood_type": "A+",
            "allergies": ["penicillin"],
            "conditions": ["asthma"],
            "emergency_contact_name": "Test Contact",
            "emergency_contact_phone": "+251900000000",
            "emergency_contact_relation": "family",
        },
    )

    assert updated.status_code == 200
    assert updated.json()["blood_type"] == "A+"
    assert updated.json()["allergies"] == ["penicillin"]


def test_profile_rejects_invalid_values(
    profile_account: tuple[TestClient, str, dict[str, str]],
) -> None:
    client, _, tokens = profile_account
    response = client.put(
        "/api/v1/profile",
        headers={"Authorization": f"Bearer {tokens['access_token']}"},
        json={"gender": "invalid", "blood_type": "X+"},
    )

    assert response.status_code == 422
