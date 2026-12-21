"""dish_videos.search_key: 같은 요리 이름의 메뉴는 검색 한 번을 같이 써요 (하루 검색 100번 제한)

Revision ID: 0013
Revises: 0012
Create Date: 2026-12-21 12:27:39

- 예전 방식(메뉴 이름 그대로 검색)으로 못 찾은 메뉴(status=none)는 지워서 새 방식으로 바로 다시 찾아요.
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = '0013'
down_revision: str | None = '0012'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column('dish_videos', sa.Column('search_key', sa.String(length=60), nullable=True))
    op.execute("DELETE FROM dish_videos WHERE status = 'none'")


def downgrade() -> None:
    op.drop_column('dish_videos', 'search_key')
