"""shopping_items.bought_on: 앞 식단에서 남아 넘겨받은 재료의 처음 산 날

Revision ID: 0009
Revises: 0008
Create Date: 2026-12-17 12:00:00

- 값이 있는 줄은 앞 식단에서 넘겨받은 재료예요. 보관 기간을 이 날부터 세요.
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = '0009'
down_revision: str | None = '0008'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column('shopping_items', sa.Column('bought_on', sa.Date(), nullable=True))


def downgrade() -> None:
    op.drop_column('shopping_items', 'bought_on')
