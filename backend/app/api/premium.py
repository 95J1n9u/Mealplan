"""구독 기능: 사진으로 먹은 메뉴 찾기, 주간 리포트와 코치 한마디."""

import base64
import binascii
from datetime import timedelta

from fastapi import APIRouter
from sqlalchemy import select

from app.api.catalog import eaten_candidates
from app.api.deps import PlanEnvDep, SessionDep, UserDep
from app.api.errors import ERROR_RESPONSES, ApiError, premium_required, validation_error
from app.models import Plan, Profile, Subscription
from app.models import PlanMeal as MealRow
from app.planner.llm_log import save_llm_call
from app.planner.types import Macros
from app.schemas.api import (
    CoachIn,
    CoachOut,
    PhotoFoodOut,
    PhotoIn,
    PhotoOut,
    WeeklyReportOut,
)
from app.services import coach, extras, usage
from app.services import plans as svc
from app.services.photo import MAX_IMAGE_BYTES, MEDIA_TYPES, clean_foods, guess_names
from app.services.report import DayRecord, weekly_report
from app.services.revenuecat import get_subscription, is_dev_account, is_premium, on_trial

router = APIRouter(tags=["premium"], responses=ERROR_RESPONSES)

PHOTO_PER_NAME = 6
REPORT_DAYS = 7
REFUSAL_REPLY = "그 질문에는 답하기 어려워요. 식단이나 음식 이야기라면 언제든 물어봐 주세요."


async def _require_premium(session, user, message: str) -> Subscription | None:
    sub = await get_subscription(session, user.id)
    if not (is_premium(sub) or is_dev_account(sub)):
        raise premium_required(message)
    return sub


@router.post("/eaten/photo", response_model=PhotoOut)
async def eaten_photo(
    body: PhotoIn, user: UserDep, session: SessionDep, env: PlanEnvDep
) -> PhotoOut:
    """사진 속 음식 이름을 Claude로 알아내고, 그 이름으로 먹은 메뉴 후보를 찾아요.

    사진은 저장하지 않고 이 요청이 끝나면 버려요. 영양 숫자는 언제나 DB 값이에요.
    """
    sub = await _require_premium(session, user, "사진으로 기록하기는 구독에서 쓸 수 있어요")
    if body.media_type not in MEDIA_TYPES:
        raise validation_error("사진 형식을 확인해 주세요")
    try:
        raw = base64.b64decode(body.image_b64, validate=True)
    except (binascii.Error, ValueError):
        raise validation_error("사진을 읽지 못했어요") from None
    if not raw or len(raw) > MAX_IMAGE_BYTES:
        raise validation_error("사진이 너무 커요. 다시 찍어 주세요")
    if env.llm_factory is None:
        raise ApiError(
            503, "ai_unavailable", "지금은 사진 찾기를 쓸 수 없어요. 검색으로 골라 주세요"
        )
    await usage.count_photo(session, user.id, trial=on_trial(sub))
    await session.commit()
    photo_llm = env.photo_llm_factory or env.llm_factory
    result = await guess_names(photo_llm(), body.image_b64, body.media_type)
    await save_llm_call(session, result)
    guesses = clean_foods(result.parsed) if result.ok else []
    foods: list[PhotoFoodOut] = []
    options = []
    seen: set[tuple[str, str]] = set()
    for g in guesses:
        found = await eaten_candidates(session, g.search, PHOTO_PER_NAME)
        if not found and g.search != g.name:
            found = await eaten_candidates(session, g.name, PHOTO_PER_NAME)
        foods.append(
            PhotoFoodOut(name=g.name, search=g.search, portion=g.portion, box=g.box, options=found)
        )
        for o in found:  # 예전 앱용: 모든 후보를 한 목록으로
            key = (o.group, o.name)
            if key not in seen:
                seen.add(key)
                options.append(o)
    await session.commit()
    return PhotoOut(names=[g.name for g in guesses], options=options, foods=foods)


@router.get("/report/weekly", response_model=WeeklyReportOut)
async def weekly(user: UserDep, session: SessionDep) -> WeeklyReportOut:
    """지난 7일 기록으로 만든 리포트와 코치 한마디 (AI 없이 계산해요).

    기록한 끼니와 식단에 없는 음식만 더해요 (체크 안 한 끼니는 안 먹은 걸로, 2026-12-30).
    오늘은 아직 먹는 중이라 모든 끼니를 기록했을 때만 세요.
    """
    await _require_premium(session, user, "주간 리포트는 구독에서 볼 수 있어요")
    today = usage.today_kst()
    since = today - timedelta(days=REPORT_DAYS)
    rows = await session.execute(
        select(MealRow, Plan)
        .join(Plan, Plan.id == MealRow.plan_id)
        .where(
            Plan.user_id == user.id,
            Plan.status == "ready",
            Plan.deleted_at.is_(None),
            MealRow.date >= since,
            MealRow.date <= today,
        )
        .order_by(Plan.created_at)
    )
    # 같은 날을 여러 식단이 덮으면 나중에 만든 식단을 써요.
    by_day: dict = {}
    for meal, plan in rows:
        prev = by_day.get(meal.date)
        if prev is None or prev[0].id != plan.id:
            if prev is not None and prev[0].created_at > plan.created_at:
                continue
            by_day[meal.date] = (plan, [])
        by_day[meal.date][1].append(meal)
    more = await extras.extras_between(session, user.id, since, today)
    days: list[DayRecord] = []
    for d, (plan, meals) in sorted(by_day.items()):
        prefs = svc.prefs_of(plan)
        t = svc.day_targets(prefs, d)
        eaten = extras.extras_macros(more.get(d, []))
        total = len(meals)
        recorded = skipped = 0
        skipped_labels: list[str] = []
        for m in meals:
            tot = m.totals or {}
            if m.state == "skipped":
                skipped += 1
                recorded += 1
                skipped_labels.append(m.slot_label)
                continue
            if m.state != "eaten":
                # "거의 안 먹어요"로 둔 끼니는 기록하지 않아도 빠뜨린 게 아니에요
                expect = prefs.log_expect.get(m.slot_index)
                if m.state == "log" and expect is not None and not expect.kcal:
                    total -= 1
                continue
            recorded += 1
            eaten = eaten + Macros(
                tot.get("kcal", 0.0),
                tot.get("protein_g", 0.0),
                tot.get("carb_g", 0.0),
                tot.get("fat_g", 0.0),
            )
        if d == today and recorded < total:
            continue
        days.append(
            DayRecord(
                date=d,
                eaten=eaten,
                target=Macros(t.kcal, t.protein, t.carb, t.fat),
                meals=total,
                recorded=recorded,
                skipped=skipped,
                skipped_labels=skipped_labels,
            )
        )
    r = weekly_report(days[-REPORT_DAYS:])
    return WeeklyReportOut(**r.__dict__)


@router.post("/coach/chat", response_model=CoachOut)
async def coach_chat(
    body: CoachIn, user: UserDep, session: SessionDep, env: PlanEnvDep
) -> CoachOut:
    """AI 코치 든든이와 대화 (구독). 영양 숫자는 서버 도구가 DB에서 꺼내 준 값만 말해요."""
    await _require_premium(session, user, "AI 코치는 구독에서 쓸 수 있어요")
    if body.messages[-1].role != "user":
        raise validation_error("물어볼 말을 적어 주세요")
    if env.chat_factory is None:
        raise ApiError(503, "ai_unavailable", "지금은 코치를 쓸 수 없어요. 잠시 뒤 다시 해 주세요")
    profile = await session.get(Profile, user.id)
    if profile is None:
        raise ApiError(409, "profile_required", "먼저 목표를 입력해 주세요")
    turns = [(m.role, m.text) for m in body.messages]
    result = await coach.reply(env.chat_factory(), session, user.id, profile, turns)
    await save_llm_call(session, result)
    await session.commit()
    if result.status == "refusal":
        return CoachOut(
            reply="그 질문에는 답하기 어려워요. 식단이나 음식 이야기라면 언제든 물어봐 주세요."
        )
    if not result.ok:
        raise ApiError(503, "ai_unavailable", "지금은 답하기 어려워요. 잠시 뒤 다시 물어봐 주세요")
    used = list(dict.fromkeys(coach.TOOL_LABELS.get(t, t) for t in result.tools_used))
    return CoachOut(reply=result.text, used=used)
