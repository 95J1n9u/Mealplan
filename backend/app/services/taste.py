"""입맛 점수 저장과 학습 (dish_prefs). 계산은 app/planner/taste.py에 있어요."""

import uuid
from collections.abc import Iterable, Mapping

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import DishPref
from app.planner.taste import nudge, onboarding_scores


async def load_scores(session: AsyncSession, user_id: uuid.UUID) -> dict[int, float]:
    rows = await session.execute(
        select(DishPref.dish_id, DishPref.score).where(DishPref.user_id == user_id)
    )
    return {dish_id: score for dish_id, score in rows.all() if score}


async def _rows(
    session: AsyncSession, user_id: uuid.UUID, dish_ids: Iterable[int]
) -> dict[int, DishPref]:
    ids = list(set(dish_ids))
    if not ids:
        return {}
    rows = await session.execute(
        select(DishPref).where(DishPref.user_id == user_id, DishPref.dish_id.in_(ids))
    )
    return {r.dish_id: r for r in rows.scalars()}


async def set_scores(session: AsyncSession, user_id: uuid.UUID, scores: Mapping[int, float]):
    """가입할 때 고른 좋아요·별로: 그 메뉴 점수를 그대로 바꿔요. 다른 메뉴 점수는 그대로예요."""
    existing = await _rows(session, user_id, scores)
    for dish_id, score in scores.items():
        row = existing.get(dish_id)
        if row is None:
            session.add(DishPref(user_id=user_id, dish_id=dish_id, score=score))
        else:
            row.score = score
    await session.flush()


async def save_onboarding(
    session: AsyncSession, user_id: uuid.UUID, liked: Iterable[int], disliked: Iterable[int]
) -> None:
    await set_scores(session, user_id, onboarding_scores(liked, disliked))


async def learn(session: AsyncSession, user_id: uuid.UUID, deltas: Mapping[int, float]) -> None:
    """바꾸기·먹은 메뉴로 점수를 조금씩 고쳐요 (-1~1 안에서)."""
    deltas = {k: v for k, v in deltas.items() if v}
    existing = await _rows(session, user_id, deltas)
    for dish_id, delta in deltas.items():
        row = existing.get(dish_id)
        if row is None:
            session.add(DishPref(user_id=user_id, dish_id=dish_id, score=nudge(0.0, delta)))
        else:
            row.score = nudge(row.score, delta)
    await session.flush()
