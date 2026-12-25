"""log_foods 이름 찾기 색인 (두 글자 조각, app/name_search.py)

Revision ID: 0018
Revises: 0017
"""

from sqlalchemy import text

from alembic import op
from app.name_index import CREATE_FUNCTION

revision = "0018"
down_revision = "0017"
branch_labels = None
depends_on = None

SMALL_TABLE = 20_000


def upgrade() -> None:
    # 41만 줄이 든 작은 운영 DB에서는 색인 만들기가 오래 걸려서, 서버가 15분 안에 못 켜지고 배포가
    # 취소됐어요. 취소된 배포가 남긴 잠금 때문에 다음 배포도 함수 만들기에서 멈췄어요 (2026-12-25).
    # 그래서 큰 표에서는 아무것도 하지 않고, 서버가 켜진 뒤 뒤에서 만들어요 (app/name_index.py).
    # 새 DB(표가 비어 있음)는 여기서 바로 만들어요.
    rows = op.get_bind().scalar(
        text(f"SELECT count(*) FROM (SELECT 1 FROM log_foods LIMIT {SMALL_TABLE + 1}) AS x")
    )
    if rows > SMALL_TABLE:
        return
    op.get_bind().exec_driver_sql(CREATE_FUNCTION)
    op.execute(
        "CREATE INDEX IF NOT EXISTS ix_log_foods_name_grams "
        "ON log_foods USING gin (name_grams(name_ko))"
    )


def downgrade() -> None:
    op.execute("DROP INDEX IF EXISTS ix_log_foods_name_grams")
    op.execute("DROP FUNCTION IF EXISTS name_grams(text)")
