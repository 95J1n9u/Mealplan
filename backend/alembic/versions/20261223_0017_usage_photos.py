"""사진으로 먹은 메뉴 찾기 횟수 (usage_counters.photos)

Revision ID: 0017
Revises: 0016
"""

import sqlalchemy as sa

from alembic import op

revision = "0017"
down_revision = "0016"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "usage_counters",
        sa.Column("photos", sa.Integer(), server_default="0", nullable=False),
    )


def downgrade() -> None:
    op.drop_column("usage_counters", "photos")
