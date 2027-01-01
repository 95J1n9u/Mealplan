"""싫어하는 재료: 프로필에 저장한 번호를 식단에서 뺄 재료 번호 전부로 펼쳐요.

묶는 규칙은 app/food_groups.py에 있어요.
"""

from collections.abc import Iterable

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.food_groups import expand_ids
from app.models import Food


async def food_names(session: AsyncSession) -> dict[int, str]:
    return dict((await session.execute(select(Food.id, Food.name_ko))).all())


async def expand_dislikes(session: AsyncSession, ids: Iterable[int] | None) -> list[int]:
    ids = list(ids or [])
    if not ids:
        return []
    return sorted(expand_ids(ids, await food_names(session)))


async def aisles_of(session: AsyncSession, ids: Iterable[int]) -> dict[int, str]:
    """고른 번호마다 매장 구역. 무리 전체(0보다 작은 번호)는 대표 재료의 구역이에요."""
    ids = list(ids)
    rows = await session.execute(
        select(Food.id, Food.aisle_code).where(Food.id.in_({abs(i) for i in ids}))
    )
    found = dict(rows.all())
    return {i: found.get(abs(i), "etc") for i in ids}
