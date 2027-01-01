import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0008_record_chunks"
down_revision = "0007_password_reset_tokens"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "record_chunks",
        sa.Column("id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("record_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("chunk_text", sa.Text(), nullable=False),
        sa.Column("embedding", postgresql.JSONB(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["record_id"], ["extracted_records.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_record_chunks_user_id", "record_chunks", ["user_id"])
    op.create_index(
        "ix_record_chunks_record_id", "record_chunks", ["record_id"], unique=True
    )


def downgrade() -> None:
    op.drop_index("ix_record_chunks_record_id", table_name="record_chunks")
    op.drop_index("ix_record_chunks_user_id", table_name="record_chunks")
    op.drop_table("record_chunks")