"""dish_videos: 메뉴마다 유튜브 요리 영상 1개, video_reports: "영상이 이상해요" 신고

Revision ID: 0012
Revises: 0011
Create Date: 2026-12-21 07:37:03

- 영상은 서버가 매일 자동으로 찾아 붙여요(YOUTUBE_API_KEY). 사람이 고른 영상(source=manual)은 바꾸지 않아요.
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = '0012'
down_revision: str | None = '0011'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table('dish_videos',
    sa.Column('dish_id', sa.Integer(), nullable=False),
    sa.Column('youtube_id', sa.String(length=16), nullable=True),
    sa.Column('title', sa.String(length=300), nullable=True),
    sa.Column('channel', sa.String(length=200), nullable=True),
    sa.Column('duration_s', sa.Integer(), nullable=True),
    sa.Column('view_count', sa.BigInteger(), nullable=True),
    sa.Column('source', sa.String(length=8), server_default='auto', nullable=False),
    sa.Column('status', sa.String(length=10), server_default='ok', nullable=False),
    sa.Column('rejected_ids', sa.ARRAY(sa.String()), server_default=sa.text("'{}'"), nullable=False),
    sa.Column('searched_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('checked_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint("source IN ('auto', 'manual')", name=op.f('ck_dish_videos_source')),
    sa.CheckConstraint("status IN ('ok', 'none', 'reported', 'gone')", name=op.f('ck_dish_videos_status')),
    sa.ForeignKeyConstraint(['dish_id'], ['dishes.id'], name=op.f('fk_dish_videos_dish_id_dishes'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('dish_id', name=op.f('pk_dish_videos'))
    )
    op.create_table('video_reports',
    sa.Column('dish_id', sa.Integer(), nullable=False),
    sa.Column('youtube_id', sa.String(length=16), nullable=False),
    sa.Column('user_id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['dish_id'], ['dishes.id'], name=op.f('fk_video_reports_dish_id_dishes'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['user_id'], ['users.id'], name=op.f('fk_video_reports_user_id_users'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('dish_id', 'youtube_id', 'user_id', name=op.f('pk_video_reports'))
    )


def downgrade() -> None:
    op.drop_table('video_reports')
    op.drop_table('dish_videos')
