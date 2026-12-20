import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0005_extracted_records"
down_revision = "0004_document_type_autodetection"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "extracted_records",
        sa.Column("id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("document_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("status", sa.String(length=32), server_default="pending_review", nullable=False),
        sa.Column("raw_json", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("confirmed_json", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.Column("schema_version", sa.Integer(), server_default="1", nullable=False),
        sa.Column("document_type", sa.String(length=32), nullable=False),
        sa.Column("hospital_name", sa.String(length=255), nullable=True),
        sa.Column("diagnosis_date", sa.Date(), nullable=True),
        sa.Column("confirmed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("rejected_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("document_type IN ('prescription', 'lab_report')", name="ck_extracted_records_document_type"),
        sa.CheckConstraint("status IN ('pending_review', 'confirmed', 'rejected')", name="ck_extracted_records_status"),
        sa.CheckConstraint(
            "(status = 'confirmed' AND confirmed_json IS NOT NULL AND confirmed_at IS NOT NULL) OR (status <> 'confirmed' AND confirmed_json IS NULL)",
            name="ck_extracted_records_confirmation",
        ),
        sa.ForeignKeyConstraint(["document_id"], ["documents.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("document_id", name="uq_extracted_records_document_id"),
    )
    op.create_index("ix_extracted_records_user_id_diagnosis_date", "extracted_records", ["user_id", "diagnosis_date"])
    op.create_index("ix_extracted_records_user_id_updated_at", "extracted_records", ["user_id", "updated_at"])

    op.create_table(
        "medications",
        sa.Column("id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("record_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("name", sa.Text(), nullable=False),
        sa.Column("dosage", sa.Text(), nullable=True),
        sa.Column("frequency", sa.Text(), nullable=True),
        sa.Column("duration", sa.Text(), nullable=True),
        sa.Column("instructions", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(["record_id"], ["extracted_records.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_medications_user_id", "medications", ["user_id"])

    op.execute(
        """
        CREATE TRIGGER trg_extracted_records_set_updated_at
        BEFORE UPDATE ON extracted_records
        FOR EACH ROW EXECUTE FUNCTION tenaye_set_updated_at()
        """
    )
    op.execute(
        """
        CREATE TRIGGER trg_medications_set_updated_at
        BEFORE UPDATE ON medications
        FOR EACH ROW EXECUTE FUNCTION tenaye_set_updated_at()
        """
    )


def downgrade() -> None:
    op.execute("DROP TRIGGER trg_medications_set_updated_at ON medications")
    op.execute("DROP TRIGGER trg_extracted_records_set_updated_at ON extracted_records")
    op.drop_index("ix_medications_user_id", table_name="medications")
    op.drop_table("medications")
    op.drop_index("ix_extracted_records_user_id_updated_at", table_name="extracted_records")
    op.drop_index("ix_extracted_records_user_id_diagnosis_date", table_name="extracted_records")
    op.drop_table("extracted_records")
