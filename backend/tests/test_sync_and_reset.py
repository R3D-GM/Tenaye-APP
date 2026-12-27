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
    email = f"sync-reset-{uuid4().hex}@example.com"
    registered = client.post(
        "/api/v1/auth/register",
        json={"full_name": "Sync Reset Test", "email": email, "password": _PASSWORD},
    )
    assert registered.status_code == 201
    tokens = registered.json()

    yield client, email, tokens

    with Session(get_engine()) as db:
        user = db.scalar(select(User).where(User.email == email))
        if user is not None:
            db.delete(user)
            db.commit()


def test_forgot_and_reset_password(
    monkeypatch: pytest.MonkeyPatch,
    account: tuple[TestClient, str, dict[str, str]],
) -> None:
    client, email, tokens = account
    sent_codes: list[tuple[str, str]] = []

    def _capture_email(recipient: str, code: str) -> None:
        sent_codes.append((recipient, code))

    monkeypatch.setattr("app.services.auth.send_password_reset_email", _capture_email)

    forgot = client.post("/api/v1/auth/forgot-password", json={"email": email})
    assert forgot.status_code == 200
    assert len(sent_codes) == 1
    assert sent_codes[0][0] == email
    code = sent_codes[0][1]

    new_password = "a brand new strong password"
    reset = client.post(
        "/api/v1/auth/reset-password",
        json={"email": email, "code": code, "new_password": new_password},
    )
    assert reset.status_code == 200

    old_refresh = client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": tokens["refresh_token"]},
    )
    assert old_refresh.status_code == 401

    login_old = client.post("/api/v1/auth/login", json={"email": email, "password": _PASSWORD})
    assert login_old.status_code == 401

    login_new = client.post("/api/v1/auth/login", json={"email": email, "password": new_password})
    assert login_new.status_code == 200


def test_sync_pull_returns_user_data(account: tuple[TestClient, str, dict[str, str]]) -> None:
    client, email, tokens = account
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}

    doc_id = uuid4()
    rec_id = uuid4()
    med_id = uuid4()
    with Session(get_engine()) as db:
        user = db.scalar(select(User).where(User.email == email))
        assert user is not None
        db.add(
            Document(
                id=doc_id,
                user_id=user.id,
                storage_key=f"test/{doc_id}.jpg",
                original_filename="rx.jpg",
                mime_type="image/jpeg",
                size_bytes=120,
                content_sha256="d" * 64,
                document_type="prescription",
                status="processed",
            )
        )
        db.flush()
        db.add(
            ExtractedRecord(
                id=rec_id,
                user_id=user.id,
                document_id=doc_id,
                status="confirmed",
                raw_json={"document_type": "prescription"},
                confirmed_json={"document_type": "prescription", "medications": [{"name": "MedA"}]},
                confirmed_at=datetime.now(UTC),
                document_type="prescription",
            )
        )
        db.flush()
        db.add(Medication(id=med_id, user_id=user.id, record_id=rec_id, name="MedA"))
        db.commit()

    response = client.get("/api/v1/sync/pull", headers=headers)
    assert response.status_code == 200
    body = response.json()
    assert any(item["id"] == str(doc_id) for item in body["documents"])
    assert any(item["id"] == str(rec_id) for item in body["records"])
    assert any(item["id"] == str(med_id) for item in body["medications"])


def test_assistant_ask_uses_confirmed_context(
    monkeypatch: pytest.MonkeyPatch,
    account: tuple[TestClient, str, dict[str, str]],
) -> None:
    client, _, tokens = account
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}
    captured: dict[str, object] = {}

    def _fake_answer(**kwargs: object) -> tuple[str, str | None, bool]:
        captured.update(kwargs)
        return ("Amoxicillin is an antibiotic. Finish the prescribed course.", None, True)

    monkeypatch.setattr("app.api.v1.assistant.answer_health_question", _fake_answer)

    response = client.post(
        "/api/v1/assistant/ask",
        headers=headers,
        json={"question": "What is my medicine for?", "language": "en"},
    )
    assert response.status_code == 200
    body = response.json()
    assert "Amoxicillin" in body["answer"]
    assert "not medical advice" in body["disclaimer"]
    assert captured["question"] == "What is my medicine for?"
    assert captured["language"] == "en"


def test_assistant_speak_returns_wav(
    monkeypatch: pytest.MonkeyPatch,
    account: tuple[TestClient, str, dict[str, str]],
) -> None:
    client, _, tokens = account
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}
    monkeypatch.setattr(
        "app.api.v1.assistant.synthesize_speech_wav",
        lambda text: b"RIFFdemoWAVE",
    )

    response = client.post(
        "/api/v1/assistant/speak",
        headers=headers,
        json={"text": "ሰላም"},
    )
    assert response.status_code == 200
    assert response.headers["content-type"] == "audio/wav"
    assert response.content == b"RIFFdemoWAVE"


def test_assistant_tips_returns_curated_fallback(
    monkeypatch: pytest.MonkeyPatch,
    account: tuple[TestClient, str, dict[str, str]],
) -> None:
    from app.services.gemini import GeminiUnavailableError

    client, _, tokens = account
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}

    def _unavailable(**_: object) -> list[dict[str, str]]:
        raise GeminiUnavailableError("offline")

    monkeypatch.setattr("app.api.v1.assistant.generate_health_tips", _unavailable)

    response = client.get("/api/v1/assistant/tips", headers=headers)
    assert response.status_code == 200
    body = response.json()
    assert body["source"] == "curated"
    assert len(body["tips"]) >= 3
    assert "title" in body["tips"][0]
    assert "body" in body["tips"][0]


def test_change_password_and_delete_account(
    account: tuple[TestClient, str, dict[str, str]],
) -> None:
    client, email, tokens = account
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}
    updated_password = "another super strong password"

    changed = client.post(
        "/api/v1/auth/change-password",
        headers=headers,
        json={"current_password": _PASSWORD, "new_password": updated_password},
    )
    assert changed.status_code == 200

    login_new = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": updated_password},
    )
    assert login_new.status_code == 200

    deleted = client.delete("/api/v1/auth/me", headers=headers)
    assert deleted.status_code == 204

    login_after_delete = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": updated_password},
    )
    assert login_after_delete.status_code == 401
