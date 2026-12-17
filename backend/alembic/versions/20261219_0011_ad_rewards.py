"""ad_rewards: 보상형 광고 표 (AdMob 서버 측 확인)

Revision ID: 0011
Revises: 0010
Create Date: 2026-12-19 09:00:00

- 무료 사용자는 광고를 끝까지 보고 식단을 만들어요. AdMob이 서버에 확인을 보내면 verified_at이 채워져요.
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = '0011'
down_revision: str | None = '0010'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        'ad_rewards',
        sa.Column('token', sa.String(length=64), nullable=False),
        sa.Column('user_id', sa.Uuid(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('verified_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('transaction_id', sa.String(length=128), nullable=True),
        sa.Column('used_at', sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], name=op.f('fk_ad_rewards_user_id_users'), ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('token', name=op.f('pk_ad_rewards')),
        sa.UniqueConstraint('transaction_id', name=op.f('uq_ad_rewards_transaction_id')),
    )
    op.create_index(op.f('ix_ad_rewards_user_id'), 'ad_rewards', ['user_id'], unique=False)


def downgrade() -> None:
    op.drop_index(op.f('ix_ad_rewards_user_id'), table_name='ad_rewards')
    op.drop_table('ad_rewards')
