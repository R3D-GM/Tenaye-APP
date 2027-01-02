"""RAG retrieval: turns a confirmed record into an embedded, searchable
chunk, and finds the most relevant chunks for a user's question instead
of stuffing every confirmed record into the prompt."""

from typing import Any
from uuid import UUID

from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.db.session import get_engine
from app.models.record import ExtractedRecord
from app.models.record_chunk import RecordChunk
from app.services.embeddings import cosine_similarity, embed_text
from app.services.gemini import GeminiUnavailableError


def _chunk_text_for_record(record: ExtractedRecord) -> str:
    """Build one plain-text chunk summarizing a confirmed record, so it
    reads naturally and embeds well (rather than embedding raw JSON)."""
    data = record.confirmed_json or {}
    lines = [
        f"Document type: {record.document_type}",
        f"Hospital/clinic: {record.hospital_name or 'unknown'}",
    ]
    if record.diagnosis_date:
        lines.append(f"Date: {record.diagnosis_date.isoformat()}")

    if record.document_type == "prescription":
        for med in data.get("medications", []) or []:
            if not isinstance(med, dict):
                continue
            lines.append(
                f"Medication: {med.get('name')}, dosage {med.get('dosage')}, "
                f"frequency {med.get('frequency')}, duration {med.get('duration')}, "
                f"instructions {med.get('instructions')}"
            )
    elif record.document_type == "lab_report":
        for result in data.get("test_results", []) or []:
            if not isinstance(result, dict):
                continue
            lines.append(
                f"Lab test: {result.get('test_name')} = {result.get('value')} "
                f"{result.get('unit')} (reference range {result.get('reference_range')}, "
                f"status {result.get('status')})"
            )

    conditions = data.get("conditions", []) or []
    if isinstance(conditions, list):
        clean_conditions = [
            c.strip() for c in conditions if isinstance(c, str) and c.strip()
        ]
        if clean_conditions:
            lines.append(f"Stated conditions: {', '.join(clean_conditions)}")

    return "\n".join(lines)


def index_confirmed_record(db: Session, record: ExtractedRecord) -> None:
    """Embed a just-confirmed record and store it for later retrieval.
    Never raises — if the embedding call fails, the record stays
    confirmed and simply isn't searchable by RAG until this is retried."""
    db.execute(delete(RecordChunk).where(RecordChunk.record_id == record.id))

    chunk_text = _chunk_text_for_record(record)
    try:
        embedding = embed_text(chunk_text, task_type="RETRIEVAL_DOCUMENT")
    except GeminiUnavailableError:
        db.commit()
        return

    db.add(
        RecordChunk(
            user_id=record.user_id,
            record_id=record.id,
            chunk_text=chunk_text,
            embedding=embedding,
        )
    )
    db.commit()


def index_confirmed_record_background(record_id: UUID) -> None:
    """Same as index_confirmed_record, but opens its own database
    session and looks the record up fresh. Use this as a FastAPI
    BackgroundTasks target so confirming a document doesn't have to
    wait on the embedding call before responding."""
    with Session(get_engine()) as db:
        record = db.get(ExtractedRecord, record_id)
        if record is not None:
            index_confirmed_record(db, record)


def _records_as_dicts(records: list[ExtractedRecord]) -> list[dict[str, Any]]:
    return [
        {
            "hospital_name": rec.hospital_name,
            "confirmed_at": rec.confirmed_at.isoformat() if rec.confirmed_at else None,
            "data": rec.confirmed_json,
        }
        for rec in records
        if rec.confirmed_json is not None
    ]


def _load_confirmed(
    db: Session, user_id: UUID, record_ids: list[UUID] | None = None
) -> list[ExtractedRecord]:
    stmt = select(ExtractedRecord).where(
        ExtractedRecord.user_id == user_id,
        ExtractedRecord.status == "confirmed",
        ExtractedRecord.deleted_at.is_(None),
    )
    if record_ids is not None:
        stmt = stmt.where(ExtractedRecord.id.in_(record_ids))
    return db.scalars(stmt).all()


def retrieve_relevant_chunks(
    db: Session,
    user_id: UUID,
    question: str,
    *,
    top_k: int = 8,
) -> list[dict[str, Any]]:
    """Return the records most relevant to the user's question.

    To keep things fast while a user only has a handful of records,
    this skips the embedding call entirely (and just returns
    everything) whenever there are top_k or fewer chunks — there's
    nothing meaningful to filter out yet, so there's no reason to pay
    for an extra Gemini call. Real semantic filtering only kicks in
    once someone has built up more history than top_k.
    """
    chunks = db.scalars(select(RecordChunk).where(RecordChunk.user_id == user_id)).all()

    if not chunks or len(chunks) <= top_k or not question.strip():
        return _records_as_dicts(_load_confirmed(db, user_id))

    try:
        query_embedding = embed_text(question, task_type="RETRIEVAL_QUERY")
    except GeminiUnavailableError:
        return _records_as_dicts(_load_confirmed(db, user_id))

    scored = sorted(
        chunks,
        key=lambda chunk: cosine_similarity(query_embedding, chunk.embedding),
        reverse=True,
    )
    top_record_ids = [chunk.record_id for chunk in scored[:top_k]]
    matched = _records_as_dicts(_load_confirmed(db, user_id, top_record_ids))
    return matched or _records_as_dicts(_load_confirmed(db, user_id))