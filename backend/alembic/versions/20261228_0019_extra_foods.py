"""식단에 없는 음식 기록 (extra_foods): 간식·야식처럼 식단 말고 더 먹은 것

Revision ID: 0019
Revises: 0018
"""

import sqlalchemy as sa

from alembic import op

revision = "0019"
down_revision = "0018"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "extra_foods",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Uuid(), nullable=False),
        sa.Column("date", sa.Date(), nullable=False),
        sa.Column("slot_label", sa.String(length=16), server_default="간식", nullable=False),
        sa.Column("dish_id", sa.Integer(), nullable=True),
        sa.Column("custom_name", sa.String(length=100), nullable=True),
        sa.Column("portion", sa.Float(), server_default="1", nullable=False),
        sa.Column("grams", sa.Float(), nullable=True),
        sa.Column("kcal", sa.Float(), nullable=False),
        sa.Column("protein_g", sa.Float(), nullable=False),
        sa.Column("carb_g", sa.Float(), nullable=False),
        sa.Column("fat_g", sa.Float(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "dish_id IS NOT NULL OR custom_name IS NOT NULL",
            name=op.f("ck_extra_foods_dish_or_custom"),
        ),
        sa.ForeignKeyConstraint(
            ["dish_id"], ["dishes.id"], name=op.f("fk_extra_foods_dish_id_dishes")
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name=op.f("fk_extra_foods_user_id_users"),
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_extra_foods")),
    )
    op.create_index("ix_extra_foods_user_date", "extra_foods", ["user_id", "date"])


def downgrade() -> None:
    op.drop_table("extra_foods")
