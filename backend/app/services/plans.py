"""식단 저장·읽기·고치기 (DB와 엔진 사이).

- 생성: POST /plans가 plans 행(status = generating)을 만들고, 백그라운드 작업이 엔진을 돌려
  plan_meals, plan_meal_items, shopping_items를 채운 뒤 ready로 바꿔요. 실패하면 failed예요.
- 엔진(최적화)은 계산이 무거워서 이벤트 루프를 막지 않게 따로 스레드에서 돌려요.
- 만든 당시의 목표와 거르기 조건은 plans.targets_snapshot에 저장해요. 나중에 프로필을 바꿔도
  이미 만든 식단의 고치기·바꾸기는 그 당시 조건으로 해요.
"""

import asyncio
import logging
import math
import random
import uuid
from collections import Counter, defaultdict
from collections.abc import Callable
from contextlib import AbstractAsyncContextManager
from dataclasses import dataclass, field
from datetime import UTC, date, datetime, timedelta

from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.allergens import guess_allergens
from app.display import buy_label
from app.models import Aisle, ExtraFood, Food, Plan, Profile, ShoppingItem
from app.models import PlanMeal as MealRow
from app.models import PlanMealItem as ItemRow
from app.planner.ai_week import pick_alternatives, plan_week_ai
from app.planner.candidates import REST_DAYS, by_role, drop_resting, filter_candidates
from app.planner.catalog import ShoppingRefs, load_catalog, load_dishes, load_shopping_refs
from app.planner.combo import clash
from app.planner.daily import (
    ProteinAdvice,
    log_fixed,
    log_item,
    planning_logs,
    protein_advice,
    strip_log_items,
)
from app.planner.llm import LLMClient
from app.planner.llm_log import save_llm_call
from app.planner.optimizer import within_tolerance
from app.planner.rebalance import rebalance_day
from app.planner.rule_picker import RulePicker, seed_for, under_week_limit
from app.planner.shopping import ShoppingLine, build_shopping_list, merge_needs, needs_for
from app.planner.taste import build_taste
from app.planner.templates import PROTEIN_BOOST_TAG, day_template, label_needs, planned_meals
from app.planner.types import (
    NEED_FREEZER,
    NEED_STEW,
    Dish,
    Macros,
    MealPrep,
    PlanDay,
    PlanItem,
    PlanMeal,
    Targets,
    fits,
    is_stew,
    shop_keys,
)
from app.planner.week import WeekPlan, plan_days, plan_days_with_basket
from app.services import extras, usage
from app.shelf_life import last_usable_day, shelf_life

log = logging.getLogger(__name__)

WEEK_DAYS = 7
ALTERNATIVES = 3
# 만들던 서버가 꺼지면(배포·재시작) 식단이 generating에 멈춰요. 이만큼 지나도 이 서버에서 만들고
# 있지 않으면 실패로 봐요. 보통 10~30초면 끝나요.
STALE_AFTER = timedelta(minutes=2)
# 메모 없이 바꿀 때 하루 합계를 직접 풀어 보고 가장 잘 맞는 3개를 골라요.
ALT_TRIALS = 8
ALT_POOL = 40
CUSTOM_ROLE = "custom"


# ── 실행 환경 (테스트에서 바꿔 끼워요) ──────────────────────────────────


@dataclass
class PlanEnv:
    session_factory: Callable[[], AbstractAsyncContextManager[AsyncSession]]
    # 메뉴 카탈로그 읽기. 테스트는 작은 카탈로그로 바꿔요.
    catalog_loader: Callable = load_catalog
    # AI 클라이언트를 새로 만들어요. None이면 AI 없이 규칙 식단만 만들어요.
    llm_factory: Callable[[], LLMClient] | None = None
    # 사진 기록용 (PHOTO_LLM_MODEL). 없으면 llm_factory를 써요
    photo_llm_factory: Callable[[], LLMClient] | None = None
    # AI 코치 대화 클라이언트 (도구를 쓰는 대화). None이면 코치를 쓸 수 없어요.
    chat_factory: Callable | None = None
    # 백그라운드 실행. 테스트는 바로 기다려요.
    spawn: Callable | None = None
    tasks: set = field(default_factory=set)

    def run_background(self, coro) -> None:
        if self.spawn is not None:
            self.spawn(coro)
            return
        task = asyncio.create_task(coro)
        self.tasks.add(task)
        task.add_done_callback(self.tasks.discard)


# ── 스냅샷 (만든 당시 조건) ──────────────────────────────────────────


@dataclass
class Prefs:
    targets: Targets
    meals_per_day: int
    household_size: int
    allergens: tuple[str, ...]
    dislike_food_ids: tuple[int, ...]
    cuisines: tuple[str, ...]
    ai_allowed: bool
    premium: bool
    # 날짜(ISO) → 다음 날로 넘긴 단백질 g
    carry: dict[str, float]
    # 밀프렙: 반복할 끼니와 며칠분씩 만들지. 없으면 매일 다른 메뉴
    prep: MealPrep | None = None
    # 점심은 도시락으로 싸 가기 좋은 메뉴만
    lunchbox: bool = False
    # 만들기 쉬운 요리 위주 (어려운 메뉴는 빼고, 쉬운 메뉴를 훨씬 자주 골라요)
    easy: bool = False
    # 목표 방향 (diet / maintain / muscle. bulk는 예전 앱 호환으로만 받아요).
    # 그 용도 메뉴를 더 자주 골라요.
    goal: str | None = None
    # 입맛: 메뉴 id → 점수(-1~1). 만들 때의 값을 남겨요 (planner/taste.py).
    taste: dict[int, float] = field(default_factory=dict)
    # "먹고 기록" 끼니 번호 → 비워 두는 영양 (planner/daily.py). 이 끼니는 엔진이 짜지 않아요.
    log_expect: dict[int, Macros] = field(default_factory=dict)
    # 1인 가구: 저녁을 2인분 만들어 다음 날 점심(도시락)에 먹어요
    solo: bool = False


def make_snapshot(
    profile: Profile,
    ai_allowed: bool,
    premium: bool,
    prep: MealPrep | None = None,
    lunchbox: bool = False,
    easy: bool = False,
    taste: dict[int, float] | None = None,
    log_expect: dict[int, Macros] | None = None,
    solo: bool = False,
    have: list[str] | None = None,
    dislikes: list[int] | None = None,
) -> dict:
    return {
        "kcal": profile.kcal,
        "protein_g": profile.protein_g,
        "carb_g": profile.carb_g,
        "fat_g": profile.fat_g,
        "meals_per_day": planned_meals(profile.meals_per_day, profile.kcal),
        "household_size": profile.household_size,
        "allergen_codes": list(profile.allergen_codes or []),
        # 고른 재료와 같은 것 전부 (품종·손질 상태가 달라도, services/dislikes.py)
        "dislike_food_ids": list(
            dislikes if dislikes is not None else profile.dislike_food_ids or []
        ),
        "cuisines": list(profile.cuisines or []),
        "goal_type": profile.goal_type,
        "ai_allowed": ai_allowed,
        "premium": premium,
        "carry": {},
        "meal_prep": ({"slots": list(prep.slots), "batch_days": prep.batch_days} if prep else None),
        "lunchbox": lunchbox,
        "easy_cooking": easy,
        "taste": {str(k): round(v, 3) for k, v in (taste or {}).items()},
        "log_expect": {str(k): _nutrition(m) for k, m in (log_expect or {}).items()},
        "solo": solo,
        "have": list(have or []),
    }


def prefs_of(plan: Plan) -> Prefs:
    s = plan.targets_snapshot
    return Prefs(
        targets=Targets(s["kcal"], s["protein_g"], s["carb_g"], s["fat_g"]),
        meals_per_day=s["meals_per_day"],
        household_size=s.get("household_size", plan.household_size),
        allergens=tuple(s.get("allergen_codes", [])),
        dislike_food_ids=tuple(s.get("dislike_food_ids", [])),
        cuisines=tuple(s.get("cuisines", [])),
        ai_allowed=bool(s.get("ai_allowed")),
        premium=bool(s.get("premium")),
        carry=dict(s.get("carry", {})),
        prep=_prep_of(s.get("meal_prep")),
        lunchbox=bool(s.get("lunchbox")),
        # 이 옵션이 생기기 전에 만든 식단은 없음으로 봐요.
        easy=bool(s.get("easy_cooking")),
        goal=s.get("goal_type"),
        taste={int(k): float(v) for k, v in (s.get("taste") or {}).items()},
        log_expect={
            int(k): Macros(v["kcal"], v["protein_g"], v["carb_g"], v["fat_g"])
            for k, v in (s.get("log_expect") or {}).items()
        },
        solo=bool(s.get("solo")),
    )


def _prep_of(raw: dict | None) -> MealPrep | None:
    if not raw:
        return None
    return MealPrep(slots=tuple(raw["slots"]), batch_days=int(raw["batch_days"]))


def day_targets(prefs: Prefs, d: date) -> Targets:
    t = prefs.targets
    return Targets(t.kcal, t.protein + prefs.carry.get(d.isoformat(), 0.0), t.carb, t.fat)


def allowed_dishes(catalog: list[Dish], prefs: Prefs, *, picking: bool = True) -> list[Dish]:
    """이 식단에 쓸 수 있는 메뉴. picking이면(엔진이 고를 때) 낯선 메뉴를 빼고
    쉬운 요리 옵션도 적용해요.

    사용자가 직접 고른 메뉴를 확인할 때는 picking=False: 알레르기·싫어하는 재료는 그대로 막지만
    어렵거나 낯선 메뉴라도 사용자가 원하면 넣을 수 있어요.
    """
    return filter_candidates(
        catalog,
        allergens=prefs.allergens,
        dislike_food_ids=prefs.dislike_food_ids,
        cuisines=prefs.cuisines,
        easy_only=prefs.easy and picking,
        familiar_only=picking,
    )


# ── 생성 ────────────────────────────────────────────────────────────


# 지금 이 서버가 만들고 있는 식단 (멈춘 식단과 오래 걸리는 식단을 가려요)
_running: set[uuid.UUID] = set()


async def generate_plan(env: PlanEnv, plan_id: uuid.UUID) -> None:
    """백그라운드 작업: 식단을 만들어 저장해요. 어떤 오류든 status = failed로 끝내요."""
    _running.add(plan_id)
    try:
        async with env.session_factory() as session:
            plan = await session.get(Plan, plan_id)
            if plan is None:
                return
            try:
                await _generate(env, session, plan)
                plan.status = "ready"
                await session.commit()
            except Exception as e:  # noqa: BLE001 - 사용자에게는 failed만 보여 줘요
                log.error("식단 생성 실패 plan=%s: %s", plan_id, type(e).__name__)
                await session.rollback()
                plan = await session.get(Plan, plan_id)
                if plan is not None:
                    await mark_failed(session, plan)
    finally:
        _running.discard(plan_id)


async def mark_failed(session: AsyncSession, plan: Plan) -> None:
    """만들던 식단을 실패로 끝내고, 쓴 하루 횟수를 돌려줘요. 여러 번 불러도 한 번만 돌려줘요."""
    done = await session.execute(
        update(Plan)
        .where(Plan.id == plan.id, Plan.status == "generating")
        .values(status="failed")
        .execution_options(synchronize_session=False)
    )
    if done.rowcount:
        await usage.give_back_plan(session, plan.user_id, usage.today_kst(plan.created_at))
    await session.commit()
    await session.refresh(plan)


async def fail_if_stale(session: AsyncSession, plan: Plan) -> None:
    """만들던 서버가 꺼져서 멈춘 식단이면 실패로 바꿔요 (앱이 끝없이 기다리지 않게)."""
    if (
        plan.status == "generating"
        and plan.id not in _running
        and datetime.now(UTC) - plan.created_at > STALE_AFTER
    ):
        log.warning("멈춘 식단을 실패로 끝냈어요 plan=%s", plan.id)
        await mark_failed(session, plan)


async def _generate(env: PlanEnv, session: AsyncSession, plan: Plan) -> None:
    prefs = prefs_of(plan)
    catalog = await env.catalog_loader(session)
    allowed = allowed_dishes(catalog, prefs)
    taste = build_taste(prefs.taste, catalog)
    recent = await _recent_dish_ids(session, plan)
    last_eaten = await _last_eaten(
        session, plan.user_id, plan.start_date, plan.start_date + timedelta(days=plan.days)
    )
    carried = await carried_leftovers(session, plan)
    start_stock = stock_of(carried, plan.start_date)
    for key, batches in have_stock(plan.targets_snapshot.get("have") or [], catalog).items():
        start_stock.setdefault(key, []).extend(batches)
    leftovers = sorted(start_stock)[:20]
    # 7일씩 나눠 짜요 (3일 식단은 한 번에 3일, 예전 한 달 식단은 7일씩 4번)
    chunks = [
        (w * WEEK_DAYS, min(WEEK_DAYS, plan.days - w * WEEK_DAYS))
        for w in range(math.ceil(plan.days / WEEK_DAYS))
    ]
    specs = day_template(prefs.meals_per_day)
    log_slots = {
        si: (specs[si].label, m)
        for si, m in planning_logs(prefs.targets, prefs.log_expect).items()
        if si < len(specs)
    }
    use_ai = env.llm_factory is not None and prefs.ai_allowed
    if not use_ai:
        log.warning(
            "규칙 식단 plan=%s (AI 키 %s, AI 허용 %s)",
            plan.id,
            "있음" if env.llm_factory is not None else "없음",
            prefs.ai_allowed,
        )

    def run_all() -> list[tuple[WeekPlan, object]]:
        """스레드에서 돌려요. AI 클라이언트도 이 스레드의 이벤트 루프에서 만들어요."""

        async def inner():
            llm = env.llm_factory() if use_ai else None
            out = []
            recent_ids = list(recent)
            eaten = dict(last_eaten)
            for w, (offset, n_days) in enumerate(chunks):
                start = plan.start_date + timedelta(days=offset)
                # 식단 id로 섞어서, 지우고 다시 만들어도 다른 식단이 나와요.
                seed = seed_for(plan.id, start)
                # 최근 먹은 메뉴는 며칠 쉬게 해요 (AI도 규칙 선택기도 이 안에서만 골라요)
                rested = drop_resting(allowed, eaten, start)
                if llm is not None:
                    r = await plan_week_ai(
                        llm,
                        catalog=catalog,
                        allowed=rested,
                        targets=prefs.targets,
                        meals_per_day=prefs.meals_per_day,
                        start_date=start,
                        seed=seed,
                        days=n_days,
                        banned_allergens=prefs.allergens,
                        cuisines=prefs.cuisines,
                        recent_ids=tuple(recent_ids),
                        leftover_foods=tuple(leftovers) if w == 0 else (),
                        start_stock=start_stock if w == 0 else None,
                        use_basket=True,
                        request_note=plan.request_note or "",
                        prep=prefs.prep,
                        lunchbox=prefs.lunchbox,
                        prefer_easy=prefs.easy,
                        goal=prefs.goal,
                        taste=taste,
                        fixed=log_fixed(n_days, log_slots),
                        solo=prefs.solo,
                        full=allowed,
                    )
                    out.append((r.plan, r.call))
                    week = r.plan
                    # 배포 서버에서 AI가 실제로 쓰였는지 로그로 확인할 수 있게 상태만 남겨요
                    # (요청 메모·목표 같은 개인 값은 남기지 않아요)
                    log.warning(
                        "AI 식단 plan=%s week=%d 결과=%s 이유=%s 모델=%s %sms",
                        plan.id,
                        w,
                        r.plan.generator,
                        r.fallback_reason or "ok",
                        r.call.model if r.call else "-",
                        r.call.latency_ms if r.call else "-",
                    )
                    if r.validation is not None and r.validation.issues:
                        # 검사에 걸린 이유별 개수만 남겨요 (메뉴 이름·개인 값 없음)
                        reasons = Counter(i.reason for i in r.validation.issues)
                        log.warning(
                            "AI 식단 검사 plan=%s week=%d 걸린 끼니 %d/%d 이유=%s",
                            plan.id,
                            w,
                            len(r.validation.failed),
                            r.validation.total,
                            dict(reasons.most_common()),
                        )
                else:
                    week = plan_days_with_basket(
                        rested,
                        prefs.targets,
                        prefs.meals_per_day,
                        start,
                        seed,
                        n_days,
                        recent_ids=tuple(recent_ids),
                        prep=prefs.prep,
                        lunchbox=prefs.lunchbox,
                        prefer_easy=prefs.easy,
                        goal=prefs.goal,
                        taste=taste,
                        start_stock=start_stock if w == 0 else None,
                        fixed=log_fixed(n_days, log_slots),
                        solo=prefs.solo,
                        full=allowed,
                    )
                    out.append((week, None))
                recent_ids = [i.dish.id for d in week.days for m in d.meals for i in m.items]
                for di, d in enumerate(week.days):
                    eaten |= {i.dish.id: week.date_of(di) for m in d.meals for i in m.items}
            return out

        return asyncio.run(inner())

    results = await asyncio.to_thread(run_all)
    for week, call in results:
        if call is not None:
            await save_llm_call(session, call, plan.id)
            await usage.count_llm_call(session, plan.user_id)
        await _save_week(session, plan, week)
    gens = {week.generator for week, _ in results}
    plan.generator = "llm" if "llm" in gens else "rules"
    if plan.generator == "llm" and env.llm_factory is not None:
        plan.llm_model = next((c.model for _, c in results if c is not None), None)
    for c in carried:
        session.add(
            ShoppingItem(
                plan_id=plan.id,
                week_index=0,
                food_id=c.food_id,
                need_g=0.0,
                leftover_g=round(c.grams, 1),
                aisle_code=c.aisle_code,
                checked=True,
                status="leftover",
                bought_on=c.bought_on,
            )
        )
    await session.flush()
    await sync_shopping(session, plan)


async def is_first_plan(session: AsyncSession, user_id) -> bool:
    """다 만든 식단이 아직 하나도 없는지 (첫 식단은 광고 없이 만들어요)."""
    made = (
        await session.execute(
            select(Plan.id).where(Plan.user_id == user_id, Plan.status == "ready").limit(1)
        )
    ).first()
    return made is None


async def ai_plan_available(session: AsyncSession, user_id, premium: bool) -> bool:
    """AI 식단을 쓸 수 있는지. 유료는 언제나, 무료는 AI로 만든 식단이 아직 없을 때(첫 식단 체험)만.

    무료 사용자의 두 번째 식단부터는 규칙 선택기로 만들어요. AI가 실패해 규칙으로
    대신 만든 식단은 체험으로 치지 않아요.
    """
    if premium:
        return True
    used = (
        await session.execute(
            select(Plan.id)
            .where(Plan.user_id == user_id, Plan.status == "ready", Plan.generator == "llm")
            .limit(1)
        )
    ).first()
    return used is None


# 최근 메뉴로 볼 앞 식단 수
RECENT_PLANS = 3


async def _recent_dish_ids(session: AsyncSession, plan: Plan) -> tuple[int, ...]:
    """바로 앞 식단 세 개(같은 사용자, ready)의 메뉴. 최근에 나온 메뉴와 주재료는 덜 고르게 해요.

    지운 식단도 셈해요. 마음에 안 들어 지우고 다시 만들 때 지운 식단과 비슷한 식단이
    다시 나오던 문제가 있었어요 (2026-12-22).
    """
    prev = (
        (
            await session.execute(
                select(Plan.id)
                .where(
                    Plan.user_id == plan.user_id,
                    Plan.id != plan.id,
                    Plan.status == "ready",
                )
                .order_by(Plan.created_at.desc())
                .limit(RECENT_PLANS)
            )
        )
        .scalars()
        .all()
    )
    if not prev:
        return ()
    rows = await session.execute(
        select(ItemRow.dish_id)
        .join(MealRow, MealRow.id == ItemRow.plan_meal_id)
        .where(MealRow.plan_id.in_(prev), ItemRow.dish_id.is_not(None))
    )
    return tuple({r[0] for r in rows})


async def _last_eaten(session: AsyncSession, user_id, start: date, until: date) -> dict[int, date]:
    """start에 가까운 날(REST_DAYS 안)부터 until 전까지 식단에 든 메뉴 → 마지막 날 (drop_resting용).

    지운 식단과 같은 날짜의 앞 식단도 셈해요 (다시 만들면 다른 메뉴가 나오게).
    안 먹은 끼니는 빼요 (산 재료로 다시 짜도 돼요).
    """
    rows = await session.execute(
        select(ItemRow.dish_id, func.max(MealRow.date))
        .join(MealRow, MealRow.id == ItemRow.plan_meal_id)
        .join(Plan, Plan.id == MealRow.plan_id)
        .where(
            Plan.user_id == user_id,
            Plan.status == "ready",
            ItemRow.dish_id.is_not(None),
            MealRow.state != "skipped",
            MealRow.date >= start - timedelta(days=max(REST_DAYS.values())),
            MealRow.date < until,
        )
        .group_by(ItemRow.dish_id)
    )
    return {dish_id: day for dish_id, day in rows}


# 이만큼보다 적게 남은 재료는 넘기지 않아요 (양념처럼 조금 남은 것)
CARRY_MIN_G = 20.0


@dataclass(frozen=True)
class CarriedFood:
    """앞 식단에서 사고 남아 이번 식단으로 넘기는 재료."""

    food_id: int
    name: str
    aisle_code: str
    grams: float
    bought_on: date
    last_day: date  # 이 날까지 먹을 수 있어요 (냉동해 두는 재료는 냉동 기간까지)


async def _prev_plan(session: AsyncSession, plan: Plan) -> Plan | None:
    """같은 사용자의 바로 앞 식단 (ready, 지우지 않은 것, 이 식단보다 늦게 시작하지 않는 것)."""
    return (
        await session.execute(
            select(Plan)
            .where(
                Plan.user_id == plan.user_id,
                Plan.id != plan.id,
                Plan.status == "ready",
                Plan.deleted_at.is_(None),
                Plan.start_date <= plan.start_date,
            )
            .order_by(Plan.created_at.desc())
            .limit(1)
        )
    ).scalar_one_or_none()


async def carried_leftovers(session: AsyncSession, plan: Plan) -> list[CarriedFood]:
    """앞 식단에서 산다고 체크했고 다 쓰지 못한 재료 중, 이번 식단 첫날에도 먹을 수 있는 것.

    산 날(넘겨받은 줄이면 처음 산 날, 아니면 그 주 첫날)부터 보관 기간(app/shelf_life)을 세요.
    산다고 체크한 줄만 넘겨요. 체크하지 않은 재료는 정말 샀는지 모르니까요.
    """
    prev = await _prev_plan(session, plan)
    if prev is None:
        return []
    return await leftovers_from(session, prev, plan.start_date)


async def leftovers_from(session: AsyncSession, prev: Plan, start: date) -> list[CarriedFood]:
    """[prev] 식단에서 산다고 체크하고 남은 재료 중 [start] 날에도 먹을 수 있는 것."""
    rows = await session.execute(
        select(ShoppingItem, Food.name_ko, Food.aisle_code)
        .join(Food, Food.id == ShoppingItem.food_id)
        .where(
            ShoppingItem.plan_id == prev.id,
            ShoppingItem.checked.is_(True),
            ShoppingItem.leftover_g > CARRY_MIN_G,
            ShoppingItem.gone_on.is_(None),
            Food.is_pantry.is_(False),
        )
        .order_by(ShoppingItem.week_index, ShoppingItem.id)
    )
    out: list[CarriedFood] = []
    for row, name, aisle in rows:
        bought = row.bought_on or prev.start_date + timedelta(days=WEEK_DAYS * row.week_index)
        last = last_usable_day(bought, shelf_life(name, aisle))
        if last < start:
            continue
        out.append(
            CarriedFood(row.food_id, name, row.aisle_code, row.leftover_g or 0.0, bought, last)
        )
    return out


# 냉장고 짐작: 산 양의 이만큼 넘게 남았으면 "넉넉히", 아니면 "조금"
FRIDGE_PLENTY_RATIO = 0.5
FRIDGE_MIN_G = 10.0


@dataclass
class FridgeItem:
    food_id: int
    name: str
    aisle_code: str
    plenty: bool
    use_first: bool
    frozen_ok: bool
    last_day: date


async def fridge(session: AsyncSession, plan: Plan, today: date) -> list[FridgeItem]:
    """냉장고(B안): 산다고 체크한 재료에서 지난 끼니(안 먹은 끼니 빼고)에 쓴 양을 빼서 짐작해요.

    양은 보여 주지 않고 넉넉히/조금, 먼저 쓰기(오늘·내일까지)만 알려 줘요. "다 썼어요"를 누른
    재료(gone_on)는 빼요. 직접 적은 메뉴(식약처 음식 등)는 재료를 모르니 빼지 않아요.
    """
    rows = await session.execute(
        select(ShoppingItem, Food.name_ko)
        .join(Food, Food.id == ShoppingItem.food_id)
        .where(
            ShoppingItem.plan_id == plan.id,
            ShoppingItem.checked.is_(True),
            ShoppingItem.gone_on.is_(None),
            Food.is_pantry.is_(False),
        )
    )
    bought: dict[int, float] = defaultdict(float)
    info: dict[int, tuple[str, str, date]] = {}
    for row, name in rows:
        bought[row.food_id] += _bought_g(row)
        on = row.bought_on or plan.start_date + timedelta(days=WEEK_DAYS * row.week_index)
        prev = info.get(row.food_id)
        if prev is None or on < prev[2]:
            info[row.food_id] = (name, row.aisle_code, on)
    if not bought:
        return []
    used_rows = await session.execute(
        select(ItemRow.dish_id, ItemRow.portion)
        .join(MealRow, MealRow.id == ItemRow.plan_meal_id)
        .where(
            MealRow.plan_id == plan.id,
            MealRow.state != "skipped",
            ItemRow.dish_id.is_not(None),
            (MealRow.date < today) | ((MealRow.date == today) & (MealRow.state == "eaten")),
        )
    )
    used_items = [(d, p) for d, p in used_rows]
    refs = await load_shopping_refs(session, [d for d, _ in used_items])
    prefs = prefs_of(plan)
    used = merge_needs(
        needs_for(used_items, refs.ingredients, prefs.household_size, refs.whole), refs.canonical
    )
    out = []
    for food_id, total in bought.items():
        left = total - used.get(food_id, 0.0)
        if left < FRIDGE_MIN_G or total <= 0:
            continue
        name, aisle, on = info[food_id]
        life = shelf_life(name, aisle)
        last = last_usable_day(on, life)
        if last < today:
            continue
        out.append(
            FridgeItem(
                food_id=food_id,
                name=name,
                aisle_code=aisle,
                plenty=left / total >= FRIDGE_PLENTY_RATIO,
                use_first=last <= today + timedelta(days=1),
                frozen_ok=life.freezable,
                last_day=last,
            )
        )
    out.sort(key=lambda f: (not f.use_first, f.last_day, f.name))
    return out


async def mark_gone(
    session: AsyncSession, plan: Plan, food_id: int, gone: bool, today: date
) -> bool:
    """냉장고에서 다 썼어요/버렸어요(gone=True), 잘못 눌렀으면 되돌려요."""
    rows = list(
        (
            await session.execute(
                select(ShoppingItem).where(
                    ShoppingItem.plan_id == plan.id, ShoppingItem.food_id == food_id
                )
            )
        ).scalars()
    )
    for r in rows:
        r.gone_on = today if gone else None
    await session.flush()
    return bool(rows)


# 첫날 고른 주재료는 양을 안 물어요: 한두 번 쓸 만큼 있다고 치고, 사흘 안에 쓰게 해요
HAVE_ASSUME_G = 300.0
HAVE_LAST_DAY = 2


def main_ingredients(catalog: list[Dish], limit: int = 30) -> list[str]:
    """첫날 주재료 칩: 주반찬·한 그릇 요리에 가장 많이 들어가는 살 재료, 많이 쓰는 순."""
    counts: Counter[str] = Counter()
    for d in catalog:
        if d.slot_role not in ("main", "one_dish") or not d.buy_amounts:
            continue
        counts[max(d.buy_amounts, key=lambda a: a.grams).key] += 1
    return [k for k, _ in counts.most_common(limit)]


def have_stock(names: list[str], catalog: list[Dish]) -> dict[str, list[tuple[int, float]]]:
    """고른 주재료 이름 → 엔진이 먼저 쓸 남은 재료. 이름이 같은 살 재료, 없으면 이름을 품은 것."""
    keys = {a.key for d in catalog for a in d.buy_amounts}
    out: dict[str, list[tuple[int, float]]] = {}
    for name in names:
        n = name.strip()
        if not n:
            continue
        hits = [n] if n in keys else sorted(k for k in keys if n in k)[:3]
        for k in hits:
            out[k] = [(HAVE_LAST_DAY, HAVE_ASSUME_G)]
    return out


def stock_of(carried: list[CarriedFood], start: date) -> dict[str, list[tuple[int, float]]]:
    """엔진(RulePicker)에 넘길 남은 재료: 장보기 이름 → [(먹을 수 있는 마지막 날 번호, g)]."""
    out: dict[str, list[tuple[int, float]]] = defaultdict(list)
    for c in carried:
        out[buy_label(c.name)].append(((c.last_day - start).days, c.grams))
    return dict(out)


async def _save_week(session: AsyncSession, plan: Plan, week: WeekPlan) -> None:
    for di, day in enumerate(week.days):
        d = week.date_of(di)
        strip_log_items(day)
        for meal in day.meals:
            row = MealRow(
                plan_id=plan.id,
                date=d,
                slot_index=meal.slot_index,
                slot_label=meal.label,
                state=meal.state if meal.state in ("locked", "log") else "planned",
                totals=_nutrition(meal.macros),
            )
            session.add(row)
            await session.flush()
            for item in meal.items:
                session.add(_item_row(row.id, item))
    await session.flush()


def _item_row(meal_id: int, item: PlanItem) -> ItemRow:
    m = item.macros
    d = item.dish
    return ItemRow(
        plan_meal_id=meal_id,
        dish_id=d.id if d.id > 0 else None,
        custom_name=d.name if d.id <= 0 else None,
        portion=item.portion,
        grams=round(d.serving_g * item.portion, 1) if d.serving_g else None,
        kcal=round(m.kcal, 1),
        protein_g=round(m.protein, 1),
        carb_g=round(m.carb, 1),
        fat_g=round(m.fat, 1),
    )


def _nutrition(m: Macros) -> dict:
    r = m.rounded()
    return {"kcal": r.kcal, "protein_g": r.protein, "carb_g": r.carb, "fat_g": r.fat}


# ── 하루 읽기·쓰기 ───────────────────────────────────────────────────


@dataclass
class LoadedDay:
    date: date
    day: PlanDay
    meal_rows: list[MealRow]
    # PlanItem → DB 행 (같은 순서)
    item_rows: dict[int, list[ItemRow]]


async def load_day(session: AsyncSession, plan: Plan, d: date) -> LoadedDay:
    prefs = prefs_of(plan)
    specs = day_template(prefs.meals_per_day)
    meal_rows = list(
        (
            await session.execute(
                select(MealRow)
                .where(MealRow.plan_id == plan.id, MealRow.date == d)
                .order_by(MealRow.slot_index)
            )
        ).scalars()
    )
    items_by_meal: dict[int, list[ItemRow]] = defaultdict(list)
    if meal_rows:
        for row in (
            await session.execute(
                select(ItemRow)
                .where(ItemRow.plan_meal_id.in_([m.id for m in meal_rows]))
                .order_by(ItemRow.id)
            )
        ).scalars():
            items_by_meal[row.plan_meal_id].append(row)
    dishes = await load_dishes(
        session, [i.dish_id for rows in items_by_meal.values() for i in rows if i.dish_id]
    )
    meals = []
    for m in meal_rows:
        spec = specs[m.slot_index] if m.slot_index < len(specs) else None
        meal = PlanMeal(
            slot_index=m.slot_index,
            label=m.slot_label,
            kcal_share=spec.kcal_share if spec else 0.0,
            state=m.state,
        )
        for row in items_by_meal[m.id]:
            meal.items.append(_plan_item(row, dishes))
        meals.append(meal)
    day = PlanDay(meals=meals, targets=day_targets(prefs, d))
    return LoadedDay(d, day, meal_rows, {m.id: items_by_meal[m.id] for m in meal_rows})


def _plan_item(row: ItemRow, dishes: dict[int, Dish]) -> PlanItem:
    if row.dish_id is not None and row.dish_id in dishes:
        return PlanItem(dish=dishes[row.dish_id], portion=row.portion)
    # 직접 입력한 메뉴(또는 영양값이 없어진 메뉴)는 저장된 숫자 그대로, 양은 바꾸지 않아요.
    per = Macros(row.kcal, row.protein_g, row.carb_g, row.fat_g).scaled(1 / (row.portion or 1))
    dish = Dish(
        id=-row.id,
        name=row.custom_name or "직접 입력",
        slot_role=CUSTOM_ROLE,
        per_serving=per,
        serving_g=(row.grams / row.portion) if row.grams and row.portion else None,
    )
    return PlanItem(dish=dish, portion=row.portion, fixed=True)


async def write_day(session: AsyncSession, loaded: LoadedDay) -> None:
    """PlanDay의 메뉴·양을 DB 행에 다시 써요.

    항목 행은 순서대로 고쳐 써서 항목 번호(item id)가 바뀌지 않아요 (바꾸기 뒤에도 같은 번호).
    항목 수가 줄면 남는 행을 지우고, 늘면 새 행을 만들어요.
    """
    for meal, row in zip(loaded.day.meals, loaded.meal_rows, strict=True):
        row.state = meal.state
        row.totals = _nutrition(meal_macros(meal))
        old_rows = loaded.item_rows.get(row.id, [])
        for old, item in zip(old_rows, meal.items, strict=False):
            new = _item_row(row.id, item)
            for col in ITEM_COLUMNS:
                setattr(old, col, getattr(new, col))
        extra = [r.id for r in old_rows[len(meal.items) :]]
        if extra:
            await session.execute(delete(ItemRow).where(ItemRow.id.in_(extra)))
        for item in meal.items[len(old_rows) :]:
            session.add(_item_row(row.id, item))
    await session.flush()


ITEM_COLUMNS = (
    "dish_id",
    "custom_name",
    "portion",
    "grams",
    "kcal",
    "protein_g",
    "carb_g",
    "fat_g",
)


def meal_macros(meal: PlanMeal) -> Macros:
    return Macros() if meal.state == "skipped" else meal.macros


def day_macros(day: PlanDay) -> Macros:
    total = Macros()
    for meal in day.meals:
        total = total + meal_macros(meal)
    return total


def day_ok(day: PlanDay) -> bool:
    return within_tolerance(day_macros(day), day.targets)


# ── 먹은 걸로 고치기 ─────────────────────────────────────────────────


@dataclass
class UpdateResult:
    loaded: LoadedDay
    shopping_changed: bool
    # 짜 준 끼니를 안 먹어서 다음 날부터 다시 짠 첫날 (없으면 None)
    replanned_from: date | None = None
    # 다시 짜면서 내일 도시락(오늘 저녁 2인분)이 없어졌어요
    lunchbox_gone: bool = False


async def update_meal(
    session: AsyncSession,
    plan: Plan,
    meal_row: MealRow,
    state: str,
    new_items: list[PlanItem] | None,
    catalog_loader: Callable = load_catalog,
) -> UpdateResult:
    """먹었어요 / 안 먹었어요 / 다르게 먹었어요를 적어요.

    그날 다른 끼니의 메뉴는 바꾸지 않아요 (합계와 간식 권고만 다시 계산해요, `day_advice`).
    짜 준 끼니(메뉴가 있던 끼니)를 안 먹었으면(skipped, 또는 다른 걸 먹음) 내일부터 남은
    재료를 먼저 쓰게 다시 짜요 (`replan_from`). 어제 끼니를 늦게 적어도 오늘과 지난 날은 그대로예요.
    먹고 기록 끼니의 기록을 취소하면(planned) 짜 준 끼니가 아니라 빈칸(log)으로 돌아가요.
    """
    if state == "planned" and meal_row.slot_index in prefs_of(plan).log_expect:
        state, new_items = "log", []
    loaded = await load_day(session, plan, meal_row.date)
    meal = next(m for m in loaded.day.meals if m.slot_index == meal_row.slot_index)
    was_planned = meal.state in ("planned", "locked") and bool(meal.items)
    skipped_items = list(meal.items)
    meal_row.off_plan = _is_off_plan(plan, meal_row, meal, state, new_items)
    if new_items is not None:
        meal.items = new_items
    meal.state = state
    for item in meal.items:
        item.fixed = True  # 먹은 끼니는 1인분 기준 그대로예요
    await write_day(session, loaded)
    replanned = None
    gone = False
    plan_old = was_planned and (state == "skipped" or new_items is not None)
    if plan_old:
        nxt = max(meal_row.date, usage.today_kst()) + timedelta(days=1)
        if nxt < plan.start_date + timedelta(days=plan.days):
            gone = await replan_from(session, plan, nxt, skipped_items, catalog_loader)
            replanned = nxt
    changed = await sync_shopping(session, plan)
    return UpdateResult(loaded, changed, replanned, gone)


def _is_off_plan(
    plan: Plan, row: MealRow, meal: PlanMeal, state: str, new_items: list[PlanItem] | None
) -> bool:
    """짜 준 메뉴가 아닌 걸 먹은 끼니인지. 메뉴를 그대로 보내면(양만 같게) 식단대로예요."""
    if state != "eaten":
        return False
    if row.slot_index in prefs_of(plan).log_expect:
        return True
    if new_items is None:
        return row.off_plan
    before = [(i.dish.id, i.portion) for i in meal.items]
    return row.off_plan or before != [(i.dish.id, i.portion) for i in new_items]


LOG_HISTORY_DAYS = 14


async def log_history(session: AsyncSession, user_id, label: str) -> list[Macros]:
    """최근 LOG_HISTORY_DAYS일 동안 이 끼니에 적은 기록 (안 먹었어요는 0). 비워 둘 몫을 배워요."""
    since = usage.today_kst() - timedelta(days=LOG_HISTORY_DAYS)
    rows = await session.execute(
        select(MealRow.state, MealRow.totals)
        .join(Plan, Plan.id == MealRow.plan_id)
        .where(
            Plan.user_id == user_id,
            MealRow.slot_label == label,
            MealRow.date >= since,
            MealRow.state.in_(("eaten", "skipped")),
        )
    )
    out = []
    for state, totals in rows:
        t = totals or {}
        out.append(
            Macros()
            if state == "skipped"
            else Macros(
                t.get("kcal", 0.0),
                t.get("protein_g", 0.0),
                t.get("carb_g", 0.0),
                t.get("fat_g", 0.0),
            )
        )
    return out


RECENT_DAYS = 30
RECENT_LIMIT = 8


@dataclass
class RecentMeal:
    """최근에 먹은 한 묶음: 식단 끼니 하나, 또는 한 번에 적은 식단에 없는 음식."""

    slot_label: str
    date: date
    items: list[tuple[ItemRow | ExtraFood, str]]


async def recent_meals(
    session: AsyncSession, user_id, label: str | None = None
) -> list[RecentMeal]:
    """최근에 먹었다고 적은 끼니 (한 번에 다시 기록하기). 같은 메뉴 묶음은 최근 것 하나만.

    직접 고른 끼니(먹고 기록, 직접 입력) → 같은 끼니(label) → 최근 순서예요.
    식단에 없는 음식은 같은 끼니 이름(간식 등)을 적을 때만 보여 줘요.
    지금 프로필의 알레르기 재료가 든 끼니는 빼요 (직접 적은 이름은 넓게 짐작해요).
    """
    today = usage.today_kst()
    since = today - timedelta(days=RECENT_DAYS)
    rows = (
        await session.execute(
            select(MealRow, Plan)
            .join(Plan, Plan.id == MealRow.plan_id)
            .where(Plan.user_id == user_id, MealRow.state == "eaten", MealRow.date >= since)
        )
    ).all()
    items: dict[int, list[ItemRow]] = defaultdict(list)
    for item in await session.scalars(
        select(ItemRow)
        .where(ItemRow.plan_meal_id.in_([meal.id for meal, _ in rows]))
        .order_by(ItemRow.id)
    ):
        items[item.plan_meal_id].append(item)
    more: dict[tuple, list[ExtraFood]] = defaultdict(list)
    for day_rows in (await extras.extras_between(session, user_id, since, today)).values():
        for e, _ in day_rows:
            if label in (None, e.slot_label):
                more[(e.date, e.slot_label, e.created_at)].append(e)
    groups = [*items.values(), *more.values()]
    dishes = await load_dishes(session, {i.dish_id for v in groups for i in v if i.dish_id})
    profile = await session.get(Profile, user_id)
    mine = set(profile.allergen_codes or []) if profile else set()

    def codes(i: ItemRow | ExtraFood) -> set[str]:
        return set(dishes[i.dish_id].allergens) if i.dish_id else guess_allergens(i.custom_name)

    found = []
    for meal, plan in rows:
        its = items[meal.id]
        own = str(meal.slot_index) in (plan.targets_snapshot.get("log_expect") or {}) or any(
            i.dish_id is None for i in its
        )
        order = (not own, meal.slot_label != label, -meal.date.toordinal(), -meal.slot_index)
        found.append((order, meal.slot_label, meal.date, its))
    for (d, slot_label, _), its in more.items():
        found.append(((False, slot_label != label, -d.toordinal(), -its[0].id), slot_label, d, its))

    out: list[RecentMeal] = []
    seen: set[tuple] = set()
    for _, slot_label, d, its in sorted(found, key=lambda f: f[0]):
        key = tuple(sorted((i.dish_id or 0, i.custom_name or "") for i in its))
        if not its or key in seen or any(codes(i) & mine for i in its):
            continue
        seen.add(key)
        named = [(i, dishes[i.dish_id].name if i.dish_id else i.custom_name or "") for i in its]
        out.append(RecentMeal(slot_label, d, named))
        if len(out) == RECENT_LIMIT:
            break
    return out


def log_slot_expect(prefs: Prefs, meal: PlanMeal) -> Macros:
    """기록 안 한 "먹고 기록" 끼니는 비워 둔 몫을 먹었다고 쳐요."""
    if meal.state == "log" and not meal.items:
        return prefs.log_expect.get(meal.slot_index, Macros())
    return Macros()


def day_advice(prefs: Prefs, day: PlanDay, extra: Macros | None = None) -> ProteinAdvice | None:
    """오늘 합계(먹은 것 + 짜 준 끼니 + 기록 안 한 끼니 몫 + 식단에 없는 음식)로 간식을 권고해요."""
    total = day_macros(day) + (extra or Macros())
    for meal in day.meals:
        total = total + log_slot_expect(prefs, meal)
    return protein_advice(day.targets.protein, total)


async def replan_from(
    session: AsyncSession,
    plan: Plan,
    start: date,
    skipped: list[PlanItem],
    catalog_loader: Callable = load_catalog,
) -> bool:
    """start부터 식단 끝까지 짜 준 끼니를 다시 짜요. 오늘은 바꾸지 않아요.

    안 먹은 끼니의 재료와 앞으로 짜 둔 끼니의 재료(이미 샀다고 봐요)를 남은 재료로 넣어
    상하기 쉬운 것부터 쓰게 해요. 먹고 기록 끼니, 사용자가 고친 끼니는 그대로 두고, 고정한
    끼니(도시락 등)는 안 먹은 끼니의 메뉴를 넘겨받은 것만 다시 짜요.
    돌려주는 값: 넘겨받은 도시락이 없어졌는지.
    """
    prefs = prefs_of(plan)
    end = plan.start_date + timedelta(days=plan.days)
    dates = [start + timedelta(days=i) for i in range((end - start).days)]
    if not dates:
        return False
    loaded = [await load_day(session, plan, d) for d in dates]
    skipped_ids = {i.dish.id for i in skipped}
    log_macros = planning_logs(prefs.targets, prefs.log_expect)
    fixed: dict[tuple[int, int], list[PlanItem]] = {}
    gone = False
    stock_items = list(skipped)
    for di, ld in enumerate(loaded):
        for meal in ld.day.meals:
            redo = meal.state == "planned" or (
                meal.state == "locked" and any(i.dish.id in skipped_ids for i in meal.items)
            )
            if meal.state == "locked" and redo:
                gone = True
            if redo:
                stock_items += meal.items
                continue
            if meal.state == "log" and not meal.items:
                exp = log_macros.get(meal.slot_index, Macros())
                fixed[(di, meal.slot_index)] = [log_item(meal.slot_index, meal.label, exp)]
            else:
                fixed[(di, meal.slot_index)] = [
                    PlanItem(dish=i.dish, portion=i.portion, fixed=True) for i in meal.items
                ]
    stock: dict[str, list[tuple[int, float]]] = defaultdict(list)
    for item in stock_items:
        for a in item.dish.buy_amounts:
            # 산 지 하루쯤 지났다고 보고 하루 덜 쳐요
            stock[a.key].append((max(0, a.keep_days - 2), a.grams * item.portion))
    catalog = await catalog_loader(session)
    # 앞서 먹은 메뉴는 쉬게 해요. 안 먹은 메뉴와 앞으로 짜 둔 메뉴는 재료를 샀으니 다시 골라도 돼요.
    eaten = await _last_eaten(session, plan.user_id, start, start)
    for i in skipped_ids:
        eaten.pop(i, None)
    allowed = allowed_dishes(catalog, prefs)
    week = await asyncio.to_thread(
        plan_days,
        drop_resting(allowed, eaten, start),
        prefs.targets,
        prefs.meals_per_day,
        start,
        seed_for(plan.id, start) + 1,
        len(dates),
        fixed=fixed,
        lunchbox=prefs.lunchbox,
        prefer_easy=prefs.easy,
        goal=prefs.goal,
        taste=build_taste(prefs.taste, catalog),
        start_stock=dict(stock),
        solo=prefs.solo,
        full=allowed,
    )
    for ld, day in zip(loaded, week.days, strict=True):
        strip_log_items(day)
        for old, new in zip(ld.day.meals, day.meals, strict=True):
            if old.state == "log" and not old.items:
                continue
            if old.state not in ("planned", "locked"):
                continue
            old.items = new.items
            old.state = new.state if new.state in ("planned", "locked") else "planned"
        await write_day(session, ld)
    return gone


async def add_snack(
    session: AsyncSession, plan: Plan, d: date, catalog_loader: Callable = load_catalog
) -> LoadedDay | None:
    """간식 더하기: 권고한 만큼 단백질을 채우는 간식 하나를 그날 마지막 끼니에 더해요.

    권고가 없으면 None. 알레르기·싫어하는 재료는 걸러진 메뉴에서만 골라요.
    """
    prefs = prefs_of(plan)
    loaded = await load_day(session, plan, d)
    extra = await extras.day_extras_macros(session, plan.user_id, d)
    advice = day_advice(prefs, loaded.day, extra)
    if advice is None or not loaded.day.meals:
        return None
    catalog = await catalog_loader(session)
    pool = [x for x in allowed_dishes(catalog, prefs, picking=False) if PROTEIN_BOOST_TAG in x.tags]
    if not pool:
        return None
    used = {i.dish.id for m in loaded.day.meals for i in m.items}
    pool.sort(
        key=lambda x: (
            x.id in used,
            abs(x.per_serving.protein - advice.short_g),
            x.per_serving.kcal,
        )
    )
    target = loaded.day.meals[-1]
    for m in loaded.day.meals:
        if m.label.endswith("간식"):
            target = m
    target.items.append(PlanItem(dish=pool[0], portion=1.0, fixed=True))
    await write_day(session, loaded)
    await sync_shopping(session, plan)
    return loaded


# ── 바꾸기 ──────────────────────────────────────────────────────────


@dataclass
class Alternative:
    dish: Dish
    portion: float
    totals: Macros
    ok: bool


async def alternatives(
    env: PlanEnv,
    session: AsyncSession,
    plan: Plan,
    meal_row: MealRow,
    item_row: ItemRow,
    note: str | None,
) -> list[Alternative]:
    prefs = prefs_of(plan)
    loaded = await load_day(session, plan, meal_row.date)
    meal_i = [m.id for m in loaded.meal_rows].index(meal_row.id)
    item_i = [r.id for r in loaded.item_rows[meal_row.id]].index(item_row.id)
    current = loaded.day.meals[meal_i].items[item_i].dish
    role = current.slot_role if current.slot_role != CUSTOM_ROLE else "main"

    catalog = await env.catalog_loader(session)
    allowed = allowed_dishes(catalog, prefs)
    used_today = {i.dish.id for m in loaded.day.meals for i in m.items}
    week_counts = await _week_counts(session, plan, meal_row.date)
    # 이번 주의 다른 메뉴에 든 재료를 쓰는 후보가 먼저 나오게 해요 (장보기 목록이 덜 늘어나요).
    others = week_counts - Counter({current.id: 1})
    by_id = {d.id: d for d in catalog}
    week_foods = {k for i in others if i in by_id for k in shop_keys(by_id[i])}
    picker = RulePicker(
        by_role(allowed),
        random.Random(seed_for(plan.id, meal_row.date) + item_row.id),
        recent_ids=(),
        week_foods=week_foods,
        prefer_easy=prefs.easy,
        goal=prefs.goal,
        taste=build_taste(prefs.taste, catalog),
    )
    picker.week_counts.update({k: v for k, v in week_counts.items() if k != current.id})
    # 이번 주 다른 메뉴와 주재료·조리법이 같은 후보는 뒤로 가요 (적은 재료로 다양하게).
    for dish_id, n in others.items():
        if dish_id in by_id:
            for _ in range(n):
                picker.note_foods(by_id[dish_id])
    need = _slot_need(prefs, meal_row)
    if is_stew(current) and not any(
        i.dish.slot_role in ("main", "one_dish") for i in loaded.day.meals[meal_i].items
    ):
        need |= {NEED_STEW}  # "밥 + 찌개" 끼니의 찌개는 든든한 찌개로만 바꿔요
    pool = [d for d in picker.sample(role, ALT_POOL, need=need) if d.id not in used_today]
    # 같은 끼니의 다른 메뉴와 어색한 조합(planner/combo.py)이 되는 후보는 뒤로 미뤄요.
    others = [i.dish for j, i in enumerate(loaded.day.meals[meal_i].items) if j != item_i]
    pool.sort(key=lambda d: any(clash(d, o) for o in others))

    if note and note.strip() and env.llm_factory is not None and prefs.ai_allowed:
        llm = env.llm_factory()
        picked, call = await pick_alternatives(llm, current, note, pool)
        await save_llm_call(session, call, plan.id)
        await usage.count_llm_call(session, plan.user_id)
        trials = picked
    else:
        trials = pool[:ALT_TRIALS]

    def try_all() -> list[Alternative]:
        out = []
        for dish in trials:
            day = _copy_day(loaded.day)
            day.meals[meal_i].items[item_i] = PlanItem(dish=dish)
            rebalance_day(day)
            totals = day_macros(day)
            portion = day.meals[meal_i].items[item_i].portion
            out.append(Alternative(dish, portion, totals, within_tolerance(totals, day.targets)))
        return out

    results = await asyncio.to_thread(try_all)
    if not (note and note.strip()):
        t = loaded.day.targets
        results.sort(key=lambda a: (not a.ok, abs(a.totals.kcal - t.kcal) / max(t.kcal, 1)))
    return results[:ALTERNATIVES]


async def swap_item(
    session: AsyncSession, plan: Plan, meal_row: MealRow, item_row: ItemRow, dish: Dish
) -> tuple[LoadedDay, bool]:
    loaded = await load_day(session, plan, meal_row.date)
    meal_i = [m.id for m in loaded.meal_rows].index(meal_row.id)
    item_i = [r.id for r in loaded.item_rows[meal_row.id]].index(item_row.id)
    loaded.day.meals[meal_i].items[item_i] = PlanItem(dish=dish)
    await asyncio.to_thread(rebalance_day, loaded.day)
    await write_day(session, loaded)
    changed = await sync_shopping(session, plan, weeks={_week_of(plan, meal_row.date)})
    return loaded, changed


async def check_swap_dish(
    env: PlanEnv, session: AsyncSession, plan: Plan, meal_row: MealRow, dish_id: int
) -> Dish | None:
    """바꿀 메뉴가 이 식단 조건(알레르기 등)에서 쓸 수 있는지, 같은 날·한 주 제한을 지키는지."""
    prefs = prefs_of(plan)
    catalog = await env.catalog_loader(session)
    allowed = allowed_dishes(catalog, prefs, picking=False)
    dish = next((d for d in allowed if d.id == dish_id), None)
    if dish is None:
        return None
    if not fits(dish, _slot_need(prefs, meal_row)):
        return None
    week_counts = await _week_counts(session, plan, meal_row.date)
    if not under_week_limit(dish, week_counts[dish_id]):
        return None
    loaded = await load_day(session, plan, meal_row.date)
    if any(i.dish.id == dish_id for m in loaded.day.meals for i in m.items):
        return None
    return dish


def _slot_need(prefs: Prefs, meal_row: MealRow) -> frozenset[str]:
    """바꿀 때도 끼니 조건을 지켜요: 아침, 도시락 점심, 밀프렙 반복 끼니(냉동 추천)."""
    specs = day_template(prefs.meals_per_day)
    label = specs[meal_row.slot_index].label if meal_row.slot_index < len(specs) else ""
    need = label_needs(label, prefs.lunchbox)
    if prefs.prep is not None and meal_row.slot_index in prefs.prep.slots:
        need |= {NEED_FREEZER}
    return need


def _copy_day(day: PlanDay) -> PlanDay:
    return PlanDay(
        meals=[
            PlanMeal(
                slot_index=m.slot_index,
                label=m.label,
                kcal_share=m.kcal_share,
                state=m.state,
                items=[PlanItem(i.dish, i.portion, i.fixed) for i in m.items],
            )
            for m in day.meals
        ],
        targets=day.targets,
    )


async def _week_counts(session: AsyncSession, plan: Plan, d: date) -> Counter[int]:
    w = _week_of(plan, d)
    start = plan.start_date + timedelta(days=WEEK_DAYS * w)
    rows = await session.execute(
        select(ItemRow.dish_id)
        .join(MealRow, MealRow.id == ItemRow.plan_meal_id)
        .where(
            MealRow.plan_id == plan.id,
            MealRow.date >= start,
            MealRow.date < start + timedelta(days=WEEK_DAYS),
            ItemRow.dish_id.is_not(None),
        )
    )
    return Counter(r[0] for r in rows)


def _week_of(plan: Plan, d: date) -> int:
    return (d - plan.start_date).days // WEEK_DAYS


# ── 장보기 ──────────────────────────────────────────────────────────


async def sync_shopping(session: AsyncSession, plan: Plan, weeks: set[int] | None = None) -> bool:
    """식단의 재료 필요량을 다시 계산해 shopping_items에 반영해요. 바뀐 게 있으면 True.

    - 안 산 줄(checked = false): 수량을 새 필요량에 맞추고, 0이 되면 not_needed
    - 산 줄(checked = true): 수량은 그대로, 남는 양을 leftover_g에 적고 남으면 leftover
    - 산 양보다 더 필요해지면 모자란 만큼 안 산 줄을 늘리거나 새로 만들어요
    - 식단과 다르게 먹은 끼니(off_plan)는 이미 먹은 거라 살 것을 늘리지 않아요. 산 재료를 썼을 수
      있어서 남는 양에서만 빼요 (사 먹은 제육볶음 재료가 장보기에 들어가던 문제, 2027-01-01)
    """
    prefs = prefs_of(plan)
    n_weeks = max(1, plan.days // WEEK_DAYS)
    weeks = weeks if weeks is not None else set(range(n_weeks))
    rows = await session.execute(
        select(MealRow.date, MealRow.off_plan, ItemRow.dish_id, ItemRow.portion)
        .join(MealRow, MealRow.id == ItemRow.plan_meal_id)
        .where(
            MealRow.plan_id == plan.id,
            MealRow.state != "skipped",
            ItemRow.dish_id.is_not(None),
        )
    )
    items_by_week: dict[int, list[tuple[int, float]]] = defaultdict(list)
    off_by_week: dict[int, list[tuple[int, float]]] = defaultdict(list)
    for d, off_plan, dish_id, portion in rows:
        by_week = off_by_week if off_plan else items_by_week
        by_week[_week_of(plan, d)].append((dish_id, portion))
    refs = await load_shopping_refs(
        session, [i for w in weeks for i, _ in items_by_week.get(w, []) + off_by_week.get(w, [])]
    )

    def week_needs(items: list[tuple[int, float]]) -> dict[int, float]:
        return merge_needs(
            needs_for(items, refs.ingredients, prefs.household_size, refs.whole), refs.canonical
        )

    changed = False
    for w in sorted(weeks):
        needs = week_needs(items_by_week.get(w, []))
        off = week_needs(off_by_week.get(w, []))
        existing = list(
            (
                await session.execute(
                    select(ShoppingItem)
                    .where(ShoppingItem.plan_id == plan.id, ShoppingItem.week_index == w)
                    .order_by(ShoppingItem.id)
                )
            ).scalars()
        )
        missing = {r.food_id for r in existing} - set(refs.foods)
        if missing:
            more = await load_shopping_refs_foods(session, missing)
            refs.foods.update(more)
        by_food: dict[int, list[ShoppingItem]] = defaultdict(list)
        for r in existing:
            by_food[r.food_id].append(r)
        for food_id in set(needs) | set(by_food):
            if food_id not in refs.foods:
                continue
            changed |= _sync_food(
                session,
                plan,
                w,
                food_id,
                needs.get(food_id, 0.0),
                off.get(food_id, 0.0),
                by_food[food_id],
                refs,
            )
    await session.flush()
    return changed


async def load_shopping_refs_foods(session: AsyncSession, food_ids: set[int]):
    from app.planner.shopping import FoodInfo

    return {
        f.id: FoodInfo(id=f.id, name=f.name_ko, aisle_code=f.aisle_code, is_pantry=f.is_pantry)
        for f in (await session.execute(select(Food).where(Food.id.in_(food_ids)))).scalars()
    }


def _line(food_id: int, need: float, refs: ShoppingRefs) -> ShoppingLine | None:
    lines = build_shopping_list(
        {food_id: need}, refs.foods, refs.purchase_units, refs.count_units, refs.aisle_order
    )
    return lines[0] if lines else None


def _bought_g(row: ShoppingItem) -> float:
    """산 줄이 실제로 산 양(g). 체크할 때의 필요량 + 남는 양이에요."""
    return row.need_g + (row.leftover_g or 0.0)


def _set(row: ShoppingItem, **values) -> bool:
    changed = False
    for k, v in values.items():
        if isinstance(v, float):
            v = round(v, 1)
        if getattr(row, k) != v:
            setattr(row, k, v)
            changed = True
    return changed


def _sync_food(
    session: AsyncSession,
    plan: Plan,
    week: int,
    food_id: int,
    need: float,
    off_need: float,
    rows: list[ShoppingItem],
    refs: ShoppingRefs,
) -> bool:
    """need: 식단에 필요한 양. off_need: 식단과 다르게 먹은 끼니가 산 재료에서 썼을 양."""
    food = refs.foods[food_id]
    changed = False
    remaining = need
    checked = [r for r in rows if r.checked]
    unchecked = [r for r in rows if not r.checked]
    for r in checked:
        bought = _bought_g(r)
        use = min(bought, max(remaining, 0.0))
        remaining -= use
        extra = min(bought - use, off_need)
        off_need -= extra
        use += extra
        leftover = bought - use
        changed |= _set(
            r,
            need_g=float(use),
            leftover_g=float(leftover),
            status="leftover" if leftover > 0.05 and not food.is_pantry else "needed",
        )
    line = _line(food_id, remaining, refs) if remaining > 0.05 else None
    if line is None:
        for r in unchecked:
            changed |= _set(
                r,
                need_g=0.0,
                buy_label=None,
                buy_qty=None,
                leftover_g=None,
                status="not_needed",
                bought_on=None,
            )
        return changed
    values = {
        "need_g": float(line.need_g),
        "buy_label": line.buy_label,
        "buy_qty": float(line.buy_qty) if line.buy_qty is not None else None,
        "leftover_g": float(line.leftover_g) if line.leftover_g is not None else None,
        "status": "needed",
        "aisle_code": line.aisle_code,
        "bought_on": None,
    }
    if unchecked:
        changed |= _set(unchecked[0], **values)
        for r in unchecked[1:]:
            changed |= _set(r, need_g=0.0, buy_label=None, buy_qty=None, status="not_needed")
    else:
        session.add(ShoppingItem(plan_id=plan.id, week_index=week, food_id=food_id, **values))
        changed = True
    return changed


async def aisle_names(session: AsyncSession) -> dict[str, tuple[str, int]]:
    return {a.code: (a.name_ko, a.sort) for a in (await session.execute(select(Aisle))).scalars()}
