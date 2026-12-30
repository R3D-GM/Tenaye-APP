from collections.abc import Iterator
from datetime import UTC, datetime
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.session import get_engine
from app.main import app
from app.models.auth import User
from app.models.document import Document
from app.models.medication import Medication
from app.models.record import ExtractedRecord

_PASSWORD = "correct horse battery staple"


@pytest.fixture
def client() -> Iterator[TestClient]:
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture
def account(client: TestClient) -> Iterator[tuple[TestClient, str, dict[str, str]]]:
    email = f"feature-{uuid4().hex}@example.com"
    registered = client.post(
        "/api/v1/auth/register",
        json={"full_name": "Feature Test", "email": email, "password": _PASSWORD},
    )
    assert registered.status_code == 201
    tokens = registered.json()

    yield client, email, tokens

    with Session(get_engine()) as db:
        user = db.scalar(select(User).where(User.email == email))
        if user is not None:
            db.delete(user)
            db.commit()


def _create_confirmed_prescription(email: str) -> tuple[str, str]:
    document_id = uuid4()
    record_id = uuid4()
    medication_id = uuid4()

    with Session(get_engine()) as db:
        user = db.scalar(select(User).where(User.email == email))
        assert user is not None

        document = Document(
            id=document_id,
            user_id=user.id,
            storage_key=f"test/{document_id}.jpg",
            original_filename="test.jpg",
            mime_type="image/jpeg",
            size_bytes=100,
            content_sha256="b" * 64,
            document_type="prescription",
            status="processed",
        )
        db.add(document)
        db.flush()

        record = ExtractedRecord(
            id=record_id,
            user_id=user.id,
            document_id=document.id,
            status="confirmed",
            raw_json={"document_type": "prescription", "medications": []},
            confirmed_json={"document_type": "prescription", "medications": [{"name": "Test Medicine"}]},
            confirmed_at=datetime.now(UTC),
            document_type="prescription",
        )
        db.add(record)
        db.flush()

        medication = Medication(
            id=medication_id,
            user_id=user.id,
            record_id=record.id,
            name="Test Medicine",
        )
        db.add(medication)
        db.commit()

    return str(record_id), str(medication_id)


def test_explanation_requires_confirmation(account: tuple[TestClient, str, dict[str, str]]) -> None:
    client, email, tokens = account
    document_id = uuid4()
    record_id = uuid4()

    with Session(get_engine()) as db:
        user = db.scalar(select(User).where(User.email == email))
        assert user is not None
        document = Document(
            id=document_id,
            user_id=user.id,
            storage_key=f"test/{document_id}.jpg",
            original_filename="test.jpg",
            mime_type="image/jpeg",
            size_bytes=100,
            content_sha256="c" * 64,
            document_type="lab_report",
            status="processed",
        )
        db.add(document)
        db.flush()
        db.add(ExtractedRecord(
            id=record_id,
            user_id=user.id,
            document_id=document.id,
            status="pending_review",
            raw_json={"document_type": "lab_report"},
            document_type="lab_report",
        ))
        db.commit()

    response = client.get(
        f"/api/v1/records/{record_id}/explanation",
        params={"language": "en"},
        headers={"Authorization": f"Bearer {tokens['access_token']}"},
    )
    assert response.status_code == 409


def test_medication_and_reminder_crud(account: tuple[TestClient, str, dict[str, str]]) -> None:
    client, email, tokens = account
    _, medication_id = _create_confirmed_prescription(email)
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}

    medications = client.get("/api/v1/medications", headers=headers)
    assert medications.status_code == 200

    created = client.post(
        f"/api/v1/medications/{medication_id}/reminders",
        headers=headers,
        json={
            "time_of_day": "08:00:00",
            "timezone": "Africa/Addis_Ababa",
            "repeat_days": [1, 2, 3, 4, 5, 6, 7],
        },
    )
    assert created.status_code == 201

    reminder_id = created.json()["id"]

    listed = client.get("/api/v1/medications/reminders", headers=headers)
    assert listed.status_code == 200
    assert any(item["id"] == reminder_id for item in listed.json())

    updated = client.patch(
        f"/api/v1/medications/reminders/{reminder_id}",
        headers=headers,
        json={"time_of_day": "09:30:00", "repeat_days": [1, 3, 5], "is_enabled": False},
    )
    assert updated.status_code == 200
    assert updated.json()["time_of_day"] == "09:30:00"
    assert updated.json()["repeat_days"] == [1, 3, 5]
    assert updated.json()["is_enabled"] is False

    deleted = client.delete(f"/api/v1/medications/reminders/{reminder_id}", headers=headers)
    assert deleted.status_code == 204

    listed_after_delete = client.get("/api/v1/medications/reminders", headers=headers)
    assert listed_after_delete.status_code == 200
    assert all(item["id"] != reminder_id for item in listed_after_delete.json())
