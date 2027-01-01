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
