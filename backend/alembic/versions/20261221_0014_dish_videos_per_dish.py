"""요리 영상을 다시 메뉴마다 따로 찾기: 묶어서 찾은 자동 영상은 지워 다시 찾아요

Revision ID: 0014
Revises: 0013
Create Date: 2026-12-21 13:00:00

- 0013에서 흔한 요리 이름으로 묶어 찾은 결과(search_key 있음, 자동)만 지워요.
  처음 방식(메뉴 이름 그대로)으로 찾은 영상과 사람이 고른 영상은 그대로 둬요.
"""
from collections.abc import Sequence

from alembic import op


revision: str = '0014'
down_revision: str | None = '0013'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.execute("DELETE FROM dish_videos WHERE search_key IS NOT NULL AND source = 'auto'")


def downgrade() -> None:
    pass
