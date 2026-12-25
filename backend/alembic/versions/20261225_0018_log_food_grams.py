"""log_foods 이름 찾기 색인 (두 글자 조각, app/name_search.py)

Revision ID: 0018
Revises: 0017
"""

from alembic import op

revision = "0018"
down_revision = "0017"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # 소문자·띄어쓰기 없는 이름의 두 글자 조각 + "마지막 글자$" (한 글자로 찾을 때)
    op.execute(
        """
        CREATE OR REPLACE FUNCTION name_grams(name text) RETURNS text[]
        LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
            SELECT array_agg(DISTINCT substr(s, i, 2)) || (right(s, 1) || '$')
            FROM (SELECT replace(lower(name), ' ', '') AS s) AS x,
                 generate_series(1, greatest(length(s) - 1, 1)) AS i
            GROUP BY s
        $$
        """
    )
    op.execute(
        "CREATE INDEX IF NOT EXISTS ix_log_foods_name_grams "
        "ON log_foods USING gin (name_grams(name_ko))"
    )
    # 식 색인은 통계가 있어야 바로 쓰여요
    op.execute("ANALYZE log_foods")


def downgrade() -> None:
    op.execute("DROP INDEX ix_log_foods_name_grams")
    op.execute("DROP FUNCTION name_grams(text)")
