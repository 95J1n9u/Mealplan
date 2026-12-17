"""profiles.goal_type: 목표 방향 (목표 입력 화면)

Revision ID: 0007
Revises: 0006
Create Date: 2026-12-17 10:00:00

- diet(감량) / maintain(유지) / muscle(근력) / bulk(벌크업). 비어 있으면 숫자만 직접 넣은 거예요.
- 키·몸무게·나이는 저장하지 않아요. 앱이 기기 안에서 계산한 숫자와 방향만 받아요.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0007"
down_revision: str | None = "0006"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("profiles", sa.Column("goal_type", sa.String(length=16), nullable=True))


def downgrade() -> None:
    op.drop_column("profiles", "goal_type")
