"""사용량 제한 (usage_counters): 무료는 3일 식단 하루 2번·바꾸기 하루 3번, 유료는 식단 하루 10회.
개발용 로그인 계정(unlimited=True)은 세기만 하고 막지 않아요.

날짜는 한국 시간 기준이에요. 한국은 서머타임이 없어서 UTC+9 고정으로 계산해요.
"""

import uuid
from datetime import UTC, date, datetime, timedelta, timezone

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.errors import limit_reached
from app.models import UsageCounter

KST = timezone(timedelta(hours=9))
# 무료 3일 식단: 하루 이만큼까지 (AD_REWARD_REQUIRED를 켜면 한 번마다 보상형 광고를 봐요)
FREE_PLANS_PER_DAY = 2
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


async def check_plan_left(
    session: AsyncSession, user_id: uuid.UUID, premium: bool, unlimited: bool = False
) -> UsageCounter:
    """오늘 식단을 더 만들 수 있는지 보기만 해요 (세지 않아요)."""
    row = await counter(session, user_id, today_kst())
    if unlimited:
        pass
    elif premium:
        if row.plans_generated >= PREMIUM_PLANS_PER_DAY:
            raise limit_reached("오늘은 식단을 더 만들 수 없어요. 내일 다시 해 주세요")
    elif row.plans_generated >= FREE_PLANS_PER_DAY:
        raise limit_reached("오늘 무료 식단을 다 만들었어요. 내일 다시 만들 수 있어요")
    return row


async def check_and_count_plan(
    session: AsyncSession, user_id: uuid.UUID, premium: bool, unlimited: bool = False
) -> None:
    row = await check_plan_left(session, user_id, premium, unlimited)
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


# 사진으로 먹은 메뉴 찾기: 하루 5번 (Claude 호출 비용을 묶어 둬요)
PHOTOS_PER_DAY = 5


async def check_and_count_photo(session: AsyncSession, user_id: uuid.UUID) -> int:
    """오늘 사진 찾기를 한 번 쓰고 남은 횟수를 돌려줘요. 다 썼으면 limit_reached."""
    row = await counter(session, user_id, today_kst())
    if row.photos >= PHOTOS_PER_DAY:
        raise limit_reached(f"사진 찾기는 하루 {PHOTOS_PER_DAY}번까지예요. 검색으로 골라 주세요")
    row.photos += 1
    return PHOTOS_PER_DAY - row.photos
