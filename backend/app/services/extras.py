"""식단에 없는 음식(간식·야식·음료처럼 더 먹은 것) 기록.

식단이 아니라 사용자와 날짜에 묶어요. 식단을 지우거나 새로 만들어도 먹은 기록은 남아요.
하루 합계·간식 권고·주간 리포트·코치가 이 값을 함께 봐요. 식단 메뉴와 장보기는 바꾸지 않아요.
영양은 다른 기록과 같이 DB 값(우리 메뉴, 식약처 표)이거나 사용자가 직접 적은 값이에요.
"""

from collections import defaultdict
from collections.abc import Iterable
from datetime import UTC, date, datetime

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import Dish, ExtraFood
from app.planner.types import Macros, PlanItem

DEFAULT_LABEL = "간식"
# 하루에 적을 수 있는 수 (잘못 눌러 끝없이 쌓이지 않게)
MAX_PER_DAY = 30

ExtraRow = tuple[ExtraFood, str]


async def extras_between(
    session: AsyncSession, user_id, start: date, end: date
) -> dict[date, list[ExtraRow]]:
    """start부터 end까지(둘 다 포함) 날짜마다 더 먹은 음식과 이름. 적은 순서예요."""
    rows = await session.execute(
        select(ExtraFood, Dish.name_ko)
        .outerjoin(Dish, Dish.id == ExtraFood.dish_id)
        .where(ExtraFood.user_id == user_id, ExtraFood.date >= start, ExtraFood.date <= end)
        .order_by(ExtraFood.id)
    )
    out: dict[date, list[ExtraRow]] = defaultdict(list)
    for row, name in rows:
        out[row.date].append((row, name or row.custom_name or ""))
    return dict(out)


def extras_macros(rows: Iterable[ExtraRow]) -> Macros:
    total = Macros()
    for r, _ in rows:
        total = total + Macros(r.kcal, r.protein_g, r.carb_g, r.fat_g)
    return total


async def day_extras_macros(session: AsyncSession, user_id, d: date) -> Macros:
    return extras_macros((await extras_between(session, user_id, d, d)).get(d, []))


async def count_on(session: AsyncSession, user_id, d: date) -> int:
    return await session.scalar(
        select(func.count())
        .select_from(ExtraFood)
        .where(ExtraFood.user_id == user_id, ExtraFood.date == d)
    )


async def add_extras(
    session: AsyncSession, user_id, d: date, label: str, items: list[PlanItem]
) -> None:
    # 한 번에 적은 음식은 시각이 같아요 (최근 먹은 것에서 한 묶음으로 보여 줘요).
    now = datetime.now(UTC)
    for item in items:
        m, dish = item.macros, item.dish
        session.add(
            ExtraFood(
                user_id=user_id,
                date=d,
                slot_label=label,
                dish_id=dish.id if dish.id > 0 else None,
                custom_name=dish.name if dish.id <= 0 else None,
                portion=item.portion,
                grams=round(dish.serving_g * item.portion, 1) if dish.serving_g else None,
                kcal=round(m.kcal, 1),
                protein_g=round(m.protein, 1),
                carb_g=round(m.carb, 1),
                fat_g=round(m.fat, 1),
                created_at=now,
            )
        )
    await session.flush()
