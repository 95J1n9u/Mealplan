"""사용량 제한 (usage_counters): 무료는 식단 주 1회·바꾸기 하루 3번, 유료는 식단 하루 10회.
개발용 로그인 계정(unlimited=True)은 세기만 하고 막지 않아요.

날짜는 한국 시간 기준이에요. 한국은 서머타임이 없어서 UTC+9 고정으로 계산해요.
"""

import uuid
from datetime import UTC, date, datetime, timedelta, timezone

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.errors import limit_reached
from app.models import UsageCounter

KST = timezone(timedelta(hours=9))
FREE_PLANS_PER_WEEK = 1
PREMIUM_PLANS_PER_DAY = 10
FREE_SWAPS_PER_DAY = 3
# 밀프렙을 유료 전용으로 할지 (무료·유료 미정, 바꾸려면 True)
MEAL_PREP_PREMIUM_ONLY = False


def today_kst(now: datetime | None = None) -> date:
    return (now or datetime.now(UTC)).astimezone(KST).date()


async def counter(session: AsyncSession, user_id: uuid.UUID, day: date) -> UsageCounter:
    await session.execute(
        insert(UsageCounter).values(user_id=user_id, day=day).on_conflict_do_nothing()
    )
    return (
        await session.execute(
            select(UsageCounter)
            .where(UsageCounter.user_id == user_id, UsageCounter.day == day)
            .with_for_update()
        )
    ).scalar_one()


async def check_and_count_plan(
    session: AsyncSession, user_id: uuid.UUID, premium: bool, unlimited: bool = False
) -> None:
    day = today_kst()
    row = await counter(session, user_id, day)
    if unlimited:
        pass
    elif premium:
        if row.plans_generated >= PREMIUM_PLANS_PER_DAY:
            raise limit_reached("오늘은 식단을 더 만들 수 없어요. 내일 다시 해 주세요")
    else:
        week_start = day - timedelta(days=day.weekday())
        used = await session.scalar(
            select(func.coalesce(func.sum(UsageCounter.plans_generated), 0)).where(
                UsageCounter.user_id == user_id,
                UsageCounter.day >= week_start,
                UsageCounter.day <= day,
            )
        )
        if used >= FREE_PLANS_PER_WEEK:
            raise limit_reached("이번 주 무료 식단을 이미 만들었어요")
    row.plans_generated += 1


async def check_swap(
    session: AsyncSession, user_id: uuid.UUID, premium: bool, unlimited: bool = False
) -> UsageCounter:
    row = await counter(session, user_id, today_kst())
    if not premium and not unlimited and row.swaps >= FREE_SWAPS_PER_DAY:
        raise limit_reached("오늘 무료 바꾸기를 다 썼어요")
    return row


async def count_llm_call(session: AsyncSession, user_id: uuid.UUID) -> None:
    row = await counter(session, user_id, today_kst())
    row.llm_calls += 1
