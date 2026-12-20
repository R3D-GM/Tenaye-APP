import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0002_health_profile"
down_revision = "0001_auth"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "health_profiles",
        sa.Column("id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("date_of_birth", sa.Date(), nullable=True),
        sa.Column("gender", sa.String(length=32), nullable=True),
        sa.Column("height_cm", sa.Numeric(precision=5, scale=1), nullable=True),
        sa.Column("weight_kg", sa.Numeric(precision=5, scale=1), nullable=True),
        sa.Column("blood_type", sa.String(length=3), nullable=True),
        sa.Column("allergies", postgresql.ARRAY(sa.Text()), server_default="{}", nullable=False),
        sa.Column("conditions", postgresql.ARRAY(sa.Text()), server_default="{}", nullable=False),
        sa.Column("emergency_contact_name", sa.Text(), nullable=True),
        sa.Column("emergency_contact_phone", sa.Text(), nullable=True),
        sa.Column("emergency_contact_relation", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "gender IS NULL OR gender IN ('female', 'male', 'intergender', 'non_binary', 'prefer_not_to_say')",
            name="ck_health_profiles_gender",
        ),
        sa.CheckConstraint(
            "blood_type IS NULL OR blood_type IN ('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-')",
            name="ck_health_profiles_blood_type",
        ),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id", name="uq_health_profiles_user_id"),
    )
    op.create_index(
        "ix_health_profiles_user_id_updated_at",
        "health_profiles",
        ["user_id", "updated_at"],
    )
    op.execute(
        """
        CREATE TRIGGER trg_health_profiles_set_updated_at
        BEFORE UPDATE ON health_profiles
        FOR EACH ROW EXECUTE FUNCTION tenaye_set_updated_at()
        """
    )


def downgrade() -> None:
    op.execute("DROP TRIGGER trg_health_profiles_set_updated_at ON health_profiles")
    op.drop_index("ix_health_profiles_user_id_updated_at", table_name="health_profiles")
    op.drop_table("health_profiles")
