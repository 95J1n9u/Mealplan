"""cuisines: 메뉴 분류를 한식·양식·중식·일식·기타로 늘리고 농식품부 레시피 출처 추가

Revision ID: 0003
Revises: 0002
Create Date: 2026-12-14 19:30:00

- dishes.cuisine: korean, other → korean, western, chinese, japanese, other
- dishes.source: mfds, own → mfds, mafra, own
- profiles.cuisines: 사용자가 고른 메뉴 분류 (비어 있으면 전부)
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0003"
down_revision: str | None = "0002"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.drop_constraint(op.f("ck_dishes_cuisine"), "dishes", type_="check")
    op.create_check_constraint(
        op.f("ck_dishes_cuisine"),
        "dishes",
        "cuisine IN ('korean', 'western', 'chinese', 'japanese', 'other')",
    )
    op.drop_constraint(op.f("ck_dishes_source"), "dishes", type_="check")
    op.create_check_constraint(
        op.f("ck_dishes_source"), "dishes", "source IN ('mfds', 'mafra', 'own')"
    )
    op.add_column(
        "profiles",
        sa.Column(
            "cuisines",
            postgresql.ARRAY(sa.String()),
            server_default=sa.text("'{}'"),
            nullable=False,
        ),
    )


def downgrade() -> None:
    op.drop_column("profiles", "cuisines")
    op.execute("UPDATE dishes SET source = 'own' WHERE source = 'mafra'")
    op.drop_constraint(op.f("ck_dishes_source"), "dishes", type_="check")
    op.create_check_constraint(op.f("ck_dishes_source"), "dishes", "source IN ('mfds', 'own')")
    op.execute(
        "UPDATE dishes SET cuisine = 'other' WHERE cuisine IN ('western', 'chinese', 'japanese')"
    )
    op.drop_constraint(op.f("ck_dishes_cuisine"), "dishes", type_="check")
    op.create_check_constraint(
        op.f("ck_dishes_cuisine"), "dishes", "cuisine IN ('korean', 'other')"
    )
