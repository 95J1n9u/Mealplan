"""plans.deleted_at: 사용자가 지운 식단

Revision ID: 0006
Revises: 0005
Create Date: 2026-12-15 18:00:00

- 지우면 끼니·장보기는 지우고 식단 줄만 남겨요. 무료 AI 첫 식단 체험을 이미 썼는지 알아야 해서예요.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0006"
down_revision: str | None = "0005"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("plans", sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True))


def downgrade() -> None:
    op.drop_column("plans", "deleted_at")
