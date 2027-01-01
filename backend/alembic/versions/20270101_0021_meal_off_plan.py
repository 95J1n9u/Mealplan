"""식단과 다르게 먹은 끼니 표시 (plan_meals.off_plan)

Revision ID: 0021
Revises: 0020
"""

import sqlalchemy as sa

from alembic import op

revision = "0021"
down_revision = "0020"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "plan_meals",
        sa.Column("off_plan", sa.Boolean(), server_default=sa.text("false"), nullable=False),
    )


def downgrade() -> None:
    op.drop_column("plan_meals", "off_plan")
