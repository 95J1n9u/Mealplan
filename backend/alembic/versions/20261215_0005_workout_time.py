"""profiles.workout_time: 운동 시간대 (목표 입력 화면)

Revision ID: 0005
Revises: 0004
Create Date: 2026-12-15 10:00:00

- morning / afternoon / evening / none. 비어 있으면 아직 안 고른 거예요.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0005"
down_revision: str | None = "0004"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("profiles", sa.Column("workout_time", sa.String(length=16), nullable=True))


def downgrade() -> None:
    op.drop_column("profiles", "workout_time")
