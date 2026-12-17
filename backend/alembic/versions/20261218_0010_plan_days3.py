"""plans.period: 무료 3일 식단(days3) 더하기

Revision ID: 0010
Revises: 0009
Create Date: 2026-12-18 09:00:00

- 무료는 3일(days3), 유료는 7일(week) 식단이에요. month(4주)는 예전 식단에만 남아요.
"""
from collections.abc import Sequence

from alembic import op


revision: str = '0010'
down_revision: str | None = '0009'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.drop_constraint(op.f('ck_plans_period'), 'plans', type_='check')
    op.create_check_constraint(
        op.f('ck_plans_period'), 'plans', "period IN ('days3', 'week', 'month')"
    )


def downgrade() -> None:
    op.execute("UPDATE plans SET period = 'week' WHERE period = 'days3'")
    op.drop_constraint(op.f('ck_plans_period'), 'plans', type_='check')
    op.create_check_constraint(op.f('ck_plans_period'), 'plans', "period IN ('week', 'month')")
