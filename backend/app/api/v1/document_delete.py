from datetime import UTC, datetime
from pathlib import Path
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.models.document import Document, ExtractionJob
from app.models.explanation import Explanation
from app.models.medication import Medication
from app.models.record import ExtractedRecord
from app.models.record_chunk import RecordChunk
from app.models.reminder import Reminder
from app.services.auth import get_active_user

router = APIRouter(prefix="/documents", tags=["documents"])
_bearer_scheme = HTTPBearer(auto_error=False)


@router.delete("/{document_id}")
def delete_document(
    document_id: UUID,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: Annotated[Session, Depends(get_db)],
) -> dict:
    if credentials is None:
        raise HTTPException(status_code=401, detail="Not authenticated")
    user = get_active_user(db, credentials.credentials)

    document = db.scalar(
        select(Document).where(
            Document.id == document_id,
            Document.user_id == user.id,
            Document.deleted_at.is_(None),
        )
    )
    if document is None:
        raise HTTPException(status_code=404, detail="Document not found")

    now = datetime.now(UTC)
    record_ids: list[str] = []
    medication_ids: list[str] = []
    reminder_ids: list[str] = []

    records = db.scalars(
        select(ExtractedRecord).where(ExtractedRecord.document_id == document.id)
    ).all()
    for record in records:
        record.deleted_at = now
        record_ids.append(str(record.id))

        medications = db.scalars(
            select(Medication).where(Medication.record_id == record.id)
        ).all()
        for medication in medications:
            medication.deleted_at = now
            medication_ids.append(str(medication.id))

            reminders = db.scalars(
                select(Reminder).where(Reminder.medication_id == medication.id)
            ).all()
            for reminder in reminders:
                reminder.deleted_at = now
                reminder_ids.append(str(reminder.id))

        db.execute(delete(RecordChunk).where(RecordChunk.record_id == record.id))
        db.execute(delete(Explanation).where(Explanation.record_id == record.id))

    db.execute(delete(ExtractionJob).where(ExtractionJob.document_id == document.id))
    document.deleted_at = now
    file_path = Path(document.storage_key)
    db.commit()
    file_path.unlink(missing_ok=True)

    return {
        "record_ids": record_ids,
        "medication_ids": medication_ids,
        "reminder_ids": reminder_ids,
    }