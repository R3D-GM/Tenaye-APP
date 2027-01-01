from datetime import UTC, datetime
from hashlib import sha256
from pathlib import Path
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status
from fastapi.responses import FileResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.db.session import get_db
from app.models.document import Document, ExtractionJob
from app.models.record import ExtractedRecord
from app.schemas.document import DocumentResponse
from app.services.auth import get_active_user
from app.services.gemini import GeminiUnavailableError, extract_prescription_or_lab
from app.services.ocr import run_ocr

router = APIRouter(prefix="/documents", tags=["documents"])
_bearer_scheme = HTTPBearer(auto_error=False)
DatabaseSession = Annotated[Session, Depends(get_db)]
_MAX_FILE_BYTES = 20 * 1024 * 1024
_ALLOWED_MIME_TYPES = {"image/jpeg", "image/png", "application/pdf"}
_UPLOAD_ROOT = Path(__file__).resolve().parents[3] / "storage" / "uploads"


def _require_user(
    credentials: HTTPAuthorizationCredentials | None,
    db: Session,
):
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Not authenticated",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return get_active_user(db, credentials.credentials)


def _document_response(document: Document) -> DocumentResponse:
    return DocumentResponse(
        id=str(document.id),
        original_filename=document.original_filename,
        mime_type=document.mime_type,
        size_bytes=document.size_bytes,
        document_type=document.document_type,
        status=document.status,
        created_at=document.created_at,
        updated_at=document.updated_at,
    )


@router.post("", response_model=DocumentResponse, status_code=status.HTTP_201_CREATED)
def upload_document(
    document_id: Annotated[UUID, Form()],
    file: Annotated[UploadFile, File()],
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> DocumentResponse:
    user = _require_user(credentials, db)

    existing = db.scalar(select(Document).where(Document.id == document_id))
    if existing is not None:
        if existing.user_id == user.id and existing.deleted_at is None:
            return _document_response(existing)
        raise HTTPException(status_code=409, detail="Document ID already exists")

    if file.content_type not in _ALLOWED_MIME_TYPES:
        raise HTTPException(status_code=415, detail="Unsupported document format")

    content = file.file.read(_MAX_FILE_BYTES + 1)
    if len(content) > _MAX_FILE_BYTES:
        raise HTTPException(status_code=413, detail="Document exceeds 20 MB")

    safe_filename = Path(file.filename or "document").name
    storage_dir = _UPLOAD_ROOT / str(user.id) / str(document_id)
    storage_dir.mkdir(parents=True, exist_ok=True)
    storage_key = str(storage_dir / safe_filename)
    Path(storage_key).write_bytes(content)

    document = Document(
        id=document_id,
        user_id=user.id,
        storage_key=storage_key,
        original_filename=safe_filename,
        mime_type=file.content_type,
        size_bytes=len(content),
        content_sha256=sha256(content).hexdigest(),
        document_type=None,
        status="uploaded",
    )
    db.add(document)
    db.flush()

    db.add(
        ExtractionJob(
            document_id=document.id,
            user_id=user.id,
            attempt=1,
            status="queued",
            ocr_provider="paddleocr+gemini-vision",
        )
    )
    db.commit()
    db.refresh(document)
    return _document_response(document)


@router.get("", response_model=list[DocumentResponse])
def list_documents(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> list[DocumentResponse]:
    user = _require_user(credentials, db)
    documents = db.scalars(
        select(Document)
        .where(Document.user_id == user.id, Document.deleted_at.is_(None))
        .order_by(Document.created_at.desc())
    ).all()
    return [_document_response(document) for document in documents]


@router.post("/{document_id}/process", response_model=DocumentResponse)
def process_document(
    document_id: UUID,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> DocumentResponse:
    user = _require_user(credentials, db)
    document = db.scalar(
        select(Document).where(
            Document.id == document_id,
            Document.user_id == user.id,
            Document.deleted_at.is_(None),
        )
    )
    if document is None:
        raise HTTPException(status_code=404, detail="Document not found")

    job = db.scalar(
        select(ExtractionJob)
        .where(
            ExtractionJob.document_id == document.id,
            ExtractionJob.user_id == user.id,
        )
        .order_by(ExtractionJob.attempt.desc())
    )
    if job is None:
        raise HTTPException(status_code=404, detail="Extraction job not found")

    job.status = "running"
    job.started_at = datetime.now(UTC)
    document.status = "processing"
    db.commit()

    try:
        result = run_ocr(document.id, document.storage_key)
        job.raw_ocr_text = result.text

        # Old keyword check, turned off so Gemini can read every file:
        # if result.document_type == "unsupported" or not result.text:
        #     job.status = "succeeded"
        #     job.finished_at = datetime.now(UTC)
        #     document.document_type = "unsupported"
        #     document.status = "failed"
        #     db.commit()
        #     db.refresh(document)
        #     return _document_response(document)

        extraction = extract_prescription_or_lab(
            raw_ocr_text=result.text,
            file_bytes=Path(document.storage_key).read_bytes(),
            mime_type=document.mime_type,
        )
        document.document_type = extraction.document_type

        if extraction.document_type == "unsupported":
            job.status = "succeeded"
            job.finished_at = datetime.now(UTC)
            document.status = "failed"
            db.commit()
            db.refresh(document)
            return _document_response(document)

        record = db.scalar(
            select(ExtractedRecord).where(
                ExtractedRecord.document_id == document.id,
                ExtractedRecord.user_id == user.id,
            )
        )
        if record is None:
            record = ExtractedRecord(
                user_id=user.id,
                document_id=document.id,
                status="pending_review",
                raw_json=extraction.data,
                document_type=extraction.document_type,
                hospital_name=extraction.data.get("hospital_name"),
            )
            db.add(record)

        job.llm_model = get_settings().gemini_model
        job.status = "succeeded"
        job.finished_at = datetime.now(UTC)
        document.status = "processed"
        db.commit()
    except Exception as error:
        job.status = "failed"
        job.error_code = "ocr_processing_failed"
        job.error_message = str(error)
        job.finished_at = datetime.now(UTC)
        document.status = "failed"
        db.commit()

    db.refresh(document)
    return _document_response(document)


@router.get("/{document_id}", response_model=DocumentResponse)
def get_document(
    document_id: UUID,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> DocumentResponse:
    user = _require_user(credentials, db)
    document = db.scalar(
        select(Document).where(
            Document.id == document_id,
            Document.user_id == user.id,
            Document.deleted_at.is_(None),
        )
    )
    if document is None:
        raise HTTPException(status_code=404, detail="Document not found")
    return _document_response(document)


@router.get("/{document_id}/file")
def get_document_file(
    document_id: UUID,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
    db: DatabaseSession,
) -> FileResponse:
    user = _require_user(credentials, db)
    document = db.scalar(
        select(Document).where(
            Document.id == document_id,
            Document.user_id == user.id,
            Document.deleted_at.is_(None),
        )
    )
    if document is None:
        raise HTTPException(status_code=404, detail="Document not found")
    file_path = Path(document.storage_key)
    if not file_path.is_file():
        raise HTTPException(status_code=404, detail="Document file not found")
    return FileResponse(
        path=file_path,
        media_type=document.mime_type,
        filename=document.original_filename,
    )