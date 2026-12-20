import sqlalchemy as sa
from alembic import op

revision = "0004_document_type_autodetection"
down_revision = "0003_documents"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_constraint("ck_documents_document_type", "documents", type_="check")
    op.alter_column("documents", "document_type", existing_type=sa.String(length=32), nullable=True)
    op.create_check_constraint(
        "ck_documents_document_type",
        "documents",
        "document_type IS NULL OR document_type IN ('prescription', 'lab_report', 'unsupported')",
    )


def downgrade() -> None:
    op.drop_constraint("ck_documents_document_type", "documents", type_="check")
    op.execute("UPDATE documents SET document_type = 'prescription' WHERE document_type IS NULL OR document_type = 'unsupported'")
    op.alter_column("documents", "document_type", existing_type=sa.String(length=32), nullable=False)
    op.create_check_constraint(
        "ck_documents_document_type",
        "documents",
        "document_type IN ('prescription', 'lab_report')",
    )
