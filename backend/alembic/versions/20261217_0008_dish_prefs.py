"""dish_prefs: 메뉴 입맛 점수 (가입할 때 고르기, 바꾸기·먹은 메뉴로 학습)

Revision ID: 0008
Revises: 0007
Create Date: 2026-12-17 01:27:17

- 점수는 -1(별로)~1(좋아요). 거르지 않고 메뉴 고르기 가중치로만 써요.
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = '0008'
down_revision: str | None = '0007'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table('dish_prefs',
    sa.Column('user_id', sa.Uuid(), nullable=False),
    sa.Column('dish_id', sa.Integer(), nullable=False),
    sa.Column('score', sa.Float(), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint('score BETWEEN -1 AND 1', name=op.f('ck_dish_prefs_score')),
    sa.ForeignKeyConstraint(['dish_id'], ['dishes.id'], name=op.f('fk_dish_prefs_dish_id_dishes'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['user_id'], ['users.id'], name=op.f('fk_dish_prefs_user_id_users'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('user_id', 'dish_id', name=op.f('pk_dish_prefs'))
    )


def downgrade() -> None:
    op.drop_table('dish_prefs')
