from datetime import date, datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    UniqueConstraint,
    Uuid,
    func,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class ExtractedRecord(Base):
    __tablename__ = "extracted_records"
    __table_args__ = (
        CheckConstraint(
            "document_type IN ('prescription', 'lab_report')",
            name="ck_extracted_records_document_type",
        ),
        CheckConstraint(
            "status IN ('pending_review', 'confirmed', 'rejected')",
            name="ck_extracted_records_status",
        ),
        CheckConstraint(
            "(status = 'confirmed' AND confirmed_json IS NOT NULL AND confirmed_at IS NOT NULL) "
            "OR (status <> 'confirmed' AND confirmed_json IS NULL)",
            name="ck_extracted_records_confirmation",
        ),
        UniqueConstraint("document_id", name="uq_extracted_records_document_id"),
        Index("ix_extracted_records_user_id_diagnosis_date", "user_id", "diagnosis_date"),
        Index("ix_extracted_records_user_id_updated_at", "user_id", "updated_at"),
    )

    id: Mapped[UUID] = mapped_column(Uuid(as_uuid=True), primary_key=True, default=uuid4)
    user_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
    )
    document_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("documents.id", ondelete="CASCADE"),
        nullable=False,
    )
    status: Mapped[str] = mapped_column(String(32), nullable=False, default="pending_review")
    raw_json: Mapped[dict] = mapped_column(JSONB, nullable=False)
    confirmed_json: Mapped[dict | None] = mapped_column(JSONB)
    schema_version: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    document_type: Mapped[str] = mapped_column(String(32), nullable=False)
    hospital_name: Mapped[str | None] = mapped_column(String(255))
    diagnosis_date: Mapped[date | None] = mapped_column(Date)
    confirmed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    rejected_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
