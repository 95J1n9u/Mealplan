"""plan_meals.state에 log("먹고 기록" 끼니) 더하기, shopping_items.gone_on (냉장고에서 다 씀),
profiles.pantry_food_ids (집에 있는 기본 재료)

Revision ID: 0016
Revises: 0015
"""

import sqlalchemy as sa

from alembic import op

revision = "0016"
down_revision = "0015"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("shopping_items", sa.Column("gone_on", sa.Date(), nullable=True))
    op.add_column("profiles", sa.Column("pantry_food_ids", sa.ARRAY(sa.Integer()), nullable=True))
    op.drop_constraint(op.f("ck_plan_meals_state"), "plan_meals", type_="check")
    op.create_check_constraint(
        op.f("ck_plan_meals_state"),
        "plan_meals",
        "state IN ('planned', 'locked', 'eaten', 'skipped', 'log')",
    )


def downgrade() -> None:
    op.drop_column("profiles", "pantry_food_ids")
    op.drop_column("shopping_items", "gone_on")
    op.execute("UPDATE plan_meals SET state = 'planned' WHERE state = 'log'")
    op.drop_constraint(op.f("ck_plan_meals_state"), "plan_meals", type_="check")
    op.create_check_constraint(
        op.f("ck_plan_meals_state"),
        "plan_meals",
        "state IN ('planned', 'locked', 'eaten', 'skipped')",
    )
