"""in_nutrition: 장보기에만 쓰고 영양 계산에서 빼는 메뉴 재료 표시

Revision ID: 0004
Revises: 0003
Create Date: 2026-12-14 22:00:00

- dish_ingredients.in_nutrition: False면 열량·탄단지·1인분 무게 계산에서 빼요
  (국물만 내고 건지는 멸치·다시마, 튀기고 남는 기름). 장보기·알레르기에는 그대로 써요.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0004"
down_revision: str | None = "0003"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "dish_ingredients",
        sa.Column("in_nutrition", sa.Boolean(), server_default="true", nullable=False),
    )


def downgrade() -> None:
    op.drop_column("dish_ingredients", "in_nutrition")
