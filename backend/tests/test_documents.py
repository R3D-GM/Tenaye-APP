from collections.abc import Iterator
from io import BytesIO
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
def document_account(client: TestClient) -> Iterator[tuple[TestClient, str, dict[str, str]]]:
    email = f"document-{uuid4().hex}@example.com"
    registered = client.post(
        "/api/v1/auth/register",
        json={"full_name": "Document Test", "email": email, "password": _PASSWORD},
    )
    assert registered.status_code == 201
    tokens = registered.json()

    yield client, email, tokens

    with Session(get_engine()) as db:
        user = db.scalar(select(User).where(User.email == email))
        if user is not None:
            db.delete(user)
            db.commit()


def test_document_upload_requires_authentication(client: TestClient) -> None:
    response = client.post(
        "/api/v1/documents",
        data={"document_id": str(uuid4())},
        files={"file": ("fake.jpg", BytesIO(b"fake"), "image/jpeg")},
    )
    assert response.status_code == 401


def test_upload_is_idempotent_and_listed(
    document_account: tuple[TestClient, str, dict[str, str]],
) -> None:
    client, _, tokens = document_account
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}
    document_id = str(uuid4())

    first = client.post(
        "/api/v1/documents",
        headers=headers,
        data={"document_id": document_id},
        files={"file": ("prescription.jpg", BytesIO(b"fake-image"), "image/jpeg")},
    )
    assert first.status_code == 201
    assert first.json()["document_type"] is None

    retry = client.post(
        "/api/v1/documents",
        headers=headers,
        data={"document_id": document_id},
        files={"file": ("prescription.jpg", BytesIO(b"fake-image"), "image/jpeg")},
    )
    assert retry.status_code == 201
    assert retry.json()["id"] == document_id

    listing = client.get("/api/v1/documents", headers=headers)
    assert listing.status_code == 200
    assert sum(item["id"] == document_id for item in listing.json()) == 1

    detail = client.get(f"/api/v1/documents/{document_id}", headers=headers)
    assert detail.status_code == 200
