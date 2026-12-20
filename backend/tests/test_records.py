from collections.abc import Iterator
from uuid import UUID, uuid4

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
def record_account(client: TestClient) -> Iterator[tuple[TestClient, str, dict[str, str]]]:
    email = f"record-{uuid4().hex}@example.com"
    registered = client.post(
        "/api/v1/auth/register",
        json={"full_name": "Record Test", "email": email, "password": _PASSWORD},
    )
    assert registered.status_code == 201
    tokens = registered.json()

    yield client, email, tokens

    with Session(get_engine()) as db:
        user = db.scalar(select(User).where(User.email == email))
        if user is not None:
            db.delete(user)
            db.commit()


def _create_pending_record(email: str, document_type: str = "prescription") -> tuple[str, str]:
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
            content_sha256="a" * 64,
            document_type=document_type,
            status="processed",
        )
        db.add(document)
        db.flush()

        record = ExtractedRecord(
            id=record_id,
            user_id=user.id,
            document_id=document.id,
            status="pending_review",
            raw_json={"document_type": document_type, "medications": []},
            document_type=document_type,
        )
        db.add(record)
        db.commit()

    return str(document_id), str(record_id)


def test_record_requires_authentication(client: TestClient) -> None:
    response = client.get(f"/api/v1/records/{uuid4()}")
    assert response.status_code == 401


def test_confirm_prescription_creates_medications(
    record_account: tuple[TestClient, str, dict[str, str]],
) -> None:
    client, email, tokens = record_account
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}
    _, record_id = _create_pending_record(email)

    response = client.patch(
        f"/api/v1/records/{record_id}/confirm",
        headers=headers,
        json={
            "confirmed_json": {
                "document_type": "prescription",
                "hospital_name": "Test Clinic",
                "medications": [{
                    "name": "Amoxicillin",
                    "dosage": "500 mg",
                    "frequency": "twice daily",
                    "duration": "7 days",
                    "instructions": "after food",
                }],
            }
        },
    )

    assert response.status_code == 200
    assert response.json()["status"] == "confirmed"

    with Session(get_engine()) as db:
        record = db.get(ExtractedRecord, UUID(record_id))
        assert record is not None
        medications = db.scalars(
            select(Medication).where(Medication.record_id == record.id)
        ).all()
        assert [medication.name for medication in medications] == ["Amoxicillin"]


def test_reject_record_requires_no_medications(
    record_account: tuple[TestClient, str, dict[str, str]],
) -> None:
    client, email, tokens = record_account
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}
    _, record_id = _create_pending_record(email, "lab_report")

    response = client.patch(f"/api/v1/records/{record_id}/reject", headers=headers)

    assert response.status_code == 200
    assert response.json()["status"] == "rejected"
