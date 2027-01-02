"""식단: 만들기(백그라운드), 목록·보기·지우기, 먹은 걸로 고치기, 바꾸기, 장보기 목록."""

import uuid
from collections import defaultdict
from datetime import UTC, date, datetime, timedelta
from typing import Annotated

from fastapi import APIRouter, Query, Response
from sqlalchemy import delete, select

from app.amount_text import amount_text, load_amount_infos
from app.api.deps import PlanEnvDep, SessionDep, UserDep
from app.api.errors import (
    ERROR_RESPONSES,
    ApiError,
    not_found,
    premium_required,
    validation_error,
)
from app.display import buy_label
from app.food_prices import buying_cost, cost_of, dish_uses, food_prices, round_won
from app.models import Dish as DishRow
from app.models import ExtraFood, Food, Plan, Profile, PurchaseUnit, ShoppingItem
from app.models import PlanMeal as MealRow
from app.models import PlanMealItem as ItemRow
from app.models.plan import PLAN_DAYS
from app.planner.daily import expected_log_macros, protein_advice
from app.planner.llm_prompt import trim_note
from app.planner.optimizer import within_tolerance
from app.planner.shopping import MINOR_NEED_G, BuyUnit, buy_text, piece_of, piece_texts
from app.planner.taste import EATEN_DELTA, SWAP_IN_DELTA, SWAP_OUT_DELTA
from app.planner.templates import BREAKFAST_LABEL, day_template
from app.planner.types import Dish, Macros, MealPrep, PlanItem
from app.schemas.api import (
    AdviceOut,
    AisleGroup,
    AlternativeOut,
    AlternativesOut,
    CheckIn,
    CustomItemIn,
    DayOut,
    DishOut,
    ExtraOut,
    ExtrasIn,
    FridgeItemOut,
    FridgeMark,
    FridgeOut,
    ItemOut,
    LeftoverOut,
    MealOut,
    MealPrepIn,
    MealUpdate,
    MealUpdateOut,
    NextLeftoversOut,
    Nutrition,
    PlanCreate,
    PlanCreated,
    PlanOut,
    PlanSummary,
    ShoppingItemOut,
    ShoppingListOut,
    ShoppingWeek,
    SwapIn,
    SwapOut,
)
from app.services import ads, usage
from app.services import extras as extras_svc
from app.services import plans as svc
from app.services import taste as taste_svc
from app.services.dislikes import expand_dislikes
from app.services.revenuecat import get_subscription, is_dev_account, is_premium
from app.shelf_life import keep_tip, last_usable_day, shelf_life

router = APIRouter(prefix="/plans", tags=["plans"], responses=ERROR_RESPONSES)

START_PAST_DAYS = 7
START_FUTURE_DAYS = 60


# ── 만들기와 보기 ────────────────────────────────────────────────────


@router.post("", status_code=202, response_model=PlanCreated)
async def create_plan(
    body: PlanCreate, user: UserDep, session: SessionDep, env: PlanEnvDep
) -> PlanCreated:
    profile = await session.get(Profile, user.id)
    if profile is None:
        raise ApiError(409, "profile_required", "먼저 목표를 입력해 주세요")
    today = usage.today_kst()
    if not (
        today - timedelta(days=START_PAST_DAYS)
        <= body.start_date
        <= today + timedelta(days=START_FUTURE_DAYS)
    ):
        raise validation_error("시작 날짜를 확인해 주세요")
    sub = await get_subscription(session, user.id)
    premium = is_premium(sub)
    period = body.period
    if period == "week" and not premium:
        # 7일 식단은 유료예요. 예전 앱이 무료에서 week로 보내도 3일 식단으로 만들어요.
        period = "days3"
    prep = None
    if body.meal_prep is not None:
        if usage.MEAL_PREP_PREMIUM_ONLY and not premium:
            raise premium_required("밀프렙 식단은 유료 구독에서 만들 수 있어요")
        n_slots = len(day_template(profile.meals_per_day))
        slots = sorted(set(body.meal_prep.slots))
        if any(s < 0 or s >= n_slots for s in slots):
            raise validation_error("반복할 끼니를 확인해 주세요")
        prep = MealPrep(slots=tuple(slots), batch_days=body.meal_prep.batch_days)
    first = await svc.is_first_plan(session, user.id)
    if ads.ad_required(premium, is_dev_account(sub), first):
        await ads.use_token(session, user.id, body.ad_token)
    await usage.check_and_count_plan(session, user.id, premium, is_dev_account(sub))

    specs = day_template(profile.meals_per_day)
    log_slots = body.log_slots
    if log_slots is None:
        log_slots = [i for i, sp in enumerate(specs) if sp.label == BREAKFAST_LABEL]
    if any(s < 0 or s >= len(specs) for s in [*log_slots, *body.skip_slots]):
        raise validation_error("기록할 끼니를 확인해 주세요")
    if len(set(log_slots)) >= len(specs):
        raise validation_error("식단에 넣을 끼니를 하나 이상 남겨 주세요")
    targets = Macros(profile.kcal, profile.protein_g, profile.carb_g, profile.fat_g)
    log_expect = {}
    for si in sorted(set(log_slots)):
        history = await svc.log_history(session, user.id, specs[si].label)
        log_expect[si] = expected_log_macros(
            targets, specs[si].kcal_share, history, skips_meal=si in body.skip_slots
        )

    # 무료는 첫 식단만 AI로 만들어요. 요청 메모는 AI만 읽으니 규칙 식단이면 버려요.
    # AI 전송은 따로 동의받지 않고 개인정보처리방침에 알려요 (이름·식별자·키·몸무게는 안 보내요).
    ai_allowed = await svc.ai_plan_available(session, user.id, premium)
    plan = Plan(
        user_id=user.id,
        period=period,
        start_date=body.start_date,
        days=PLAN_DAYS[period],
        status="generating",
        targets_snapshot=svc.make_snapshot(
            profile,
            ai_allowed,
            premium,
            prep,
            body.lunchbox,
            body.easy_cooking,
            await taste_svc.load_scores(session, user.id),
            log_expect,
            body.solo,
            [n.strip()[:30] for n in body.have_items if n.strip()],
            await expand_dislikes(session, profile.dislike_food_ids),
        ),
        household_size=profile.household_size,
        request_note=(trim_note(body.request_note) or None) if ai_allowed else None,
    )
    session.add(plan)
    await session.commit()
    env.run_background(svc.generate_plan(env, plan.id))
    return PlanCreated(plan_id=plan.id, status=plan.status)


@router.get("", response_model=list[PlanSummary])
async def list_plans(user: UserDep, session: SessionDep) -> list[PlanSummary]:
    rows = await session.execute(
        select(Plan)
        .where(Plan.user_id == user.id, Plan.deleted_at.is_(None))
        .order_by(Plan.created_at.desc())
        .limit(100)
    )
    return [PlanSummary.model_validate(p, from_attributes=True) for p in rows.scalars()]


async def _own_plan(session, user, plan_id: uuid.UUID) -> Plan:
    plan = await session.get(Plan, plan_id)
    if plan is None or plan.user_id != user.id or plan.deleted_at is not None:
        raise not_found("식단을 찾을 수 없어요")
    await svc.fail_if_stale(session, plan)
    return plan


async def _ready_plan(session, user, plan_id: uuid.UUID) -> Plan:
    plan = await _own_plan(session, user, plan_id)
    if plan.status != "ready":
        raise ApiError(409, "plan_not_ready", "식단을 아직 만드는 중이에요")
    return plan


@router.delete("/{plan_id}", status_code=204)
async def delete_plan(plan_id: uuid.UUID, user: UserDep, session: SessionDep) -> Response:
    """식단을 지워요. 끼니·장보기는 지우고, 식단 줄은 지운 표시만 남겨요.

    무료 AI 첫 식단 체험을 이미 썼는지 알아야 해서 줄을 남겨요. 사용량(usage_counters)도
    그대로라서 지웠다가 다시 만들어도 횟수가 돌아오지 않아요.
    """
    plan = await _own_plan(session, user, plan_id)
    if plan.status == "generating":
        raise ApiError(409, "plan_not_ready", "식단을 만드는 중이에요. 다 만든 뒤에 지워 주세요")
    await session.execute(delete(ShoppingItem).where(ShoppingItem.plan_id == plan.id))
    await session.execute(delete(MealRow).where(MealRow.plan_id == plan.id))
    plan.deleted_at = datetime.now(UTC)
    plan.request_note = None
    await session.commit()
    return Response(status_code=204)


@router.get("/{plan_id}", response_model=PlanOut)
async def get_plan(plan_id: uuid.UUID, user: UserDep, session: SessionDep) -> PlanOut:
    plan = await _own_plan(session, user, plan_id)
    prefs = svc.prefs_of(plan)
    days = await _days_out(session, plan) if plan.status == "ready" else []
    return PlanOut(
        id=plan.id,
        period=plan.period,
        start_date=plan.start_date,
        status=plan.status,
        generator=plan.generator,
        targets=_n(prefs.targets),
        household_size=plan.household_size,
        request_note=plan.request_note,
        meal_prep=(
            MealPrepIn(slots=list(prefs.prep.slots), batch_days=prefs.prep.batch_days)
            if prefs.prep
            else None
        ),
        lunchbox=prefs.lunchbox,
        easy_cooking=prefs.easy,
        days=days,
    )


def _n(m: Macros) -> Nutrition:
    r = m.rounded()
    return Nutrition(kcal=r.kcal, protein_g=r.protein, carb_g=r.carb, fat_g=r.fat)


def _n_dict(d: dict | None) -> Nutrition:
    d = d or {}
    return Nutrition(
        kcal=d.get("kcal", 0),
        protein_g=d.get("protein_g", 0),
        carb_g=d.get("carb_g", 0),
        fat_g=d.get("fat_g", 0),
    )


def _meal_cost(meal: MealRow, items: list[ItemRow], uses: dict) -> dict:
    """해 먹는 끼니의 재료비. 밖에서 먹었거나 직접 적은 음식이 있으면 셈하지 않아요."""
    if meal.off_plan or meal.state == "skipped" or not items or any(not i.dish_id for i in items):
        return {}
    cost = cost_of((n, g * i.portion) for i in items for n, g in uses.get(i.dish_id, []))
    return {} if cost is None else {"cost_won": cost.won, "cost_missing": list(cost.missing)}


async def _days_out(session, plan: Plan, only: date | None = None) -> list[DayOut]:
    stmt = select(MealRow).where(MealRow.plan_id == plan.id)
    if only is not None:
        stmt = stmt.where(MealRow.date == only)
    meals = list((await session.execute(stmt.order_by(MealRow.date, MealRow.slot_index))).scalars())
    items: dict[int, list[tuple[ItemRow, str | None]]] = defaultdict(list)
    if meals:
        rows = await session.execute(
            select(ItemRow, DishRow.name_ko)
            .outerjoin(DishRow, DishRow.id == ItemRow.dish_id)
            .where(ItemRow.plan_meal_id.in_([m.id for m in meals]))
            .order_by(ItemRow.id)
        )
        for item, name in rows:
            items[item.plan_meal_id].append((item, name))
    dish_ids = [i.dish_id for its in items.values() for i, _ in its]
    infos = await load_amount_infos(session, dish_ids)
    uses = await dish_uses(session, dish_ids)
    prefs = svc.prefs_of(plan)
    by_date: dict[date, list[MealRow]] = defaultdict(list)
    for m in meals:
        by_date[m.date].append(m)
    extras = (
        await extras_svc.extras_between(session, plan.user_id, min(by_date), max(by_date))
        if by_date
        else {}
    )
    out = []
    for d, day_meals in sorted(by_date.items()):
        targets = svc.day_targets(prefs, d)
        more = extras.get(d, [])
        meal_outs = []
        total = extras_svc.extras_macros(more)
        expect = Macros()
        for m in day_meals:
            t = _n_dict(m.totals)
            total = total + Macros(t.kcal, t.protein_g, t.carb_g, t.fat_g)
            if m.state == "log" and not items[m.id]:
                expect = expect + prefs.log_expect.get(m.slot_index, Macros())
            meal_outs.append(
                MealOut(
                    id=m.id,
                    slot_index=m.slot_index,
                    label=m.slot_label,
                    state=m.state,
                    totals=t,
                    **_meal_cost(m, [i for i, _ in items[m.id]], uses),
                    items=[
                        ItemOut(
                            id=i.id,
                            dish_id=i.dish_id,
                            name=name or i.custom_name or "",
                            portion=i.portion,
                            grams=i.grams,
                            nutrition=Nutrition(
                                kcal=i.kcal, protein_g=i.protein_g, carb_g=i.carb_g, fat_g=i.fat_g
                            ),
                            amount_text=(
                                amount_text(i.portion, i.grams, infos.get(i.dish_id))
                                if i.dish_id is not None
                                else None
                            ),
                        )
                        for i, name in items[m.id]
                    ],
                )
            )
        out.append(
            DayOut(
                date=d,
                targets=_n(targets),
                totals=_n(total),
                within_tolerance=within_tolerance(total + expect, targets),
                meals=meal_outs,
                extras=[
                    ExtraOut(
                        id=e.id,
                        slot_label=e.slot_label,
                        dish_id=e.dish_id,
                        name=name,
                        portion=e.portion,
                        nutrition=Nutrition(
                            kcal=e.kcal, protein_g=e.protein_g, carb_g=e.carb_g, fat_g=e.fat_g
                        ),
                    )
                    for e, name in more
                ],
                advice=_advice(protein_advice(targets.protein, total + expect)),
            )
        )
    return out


def _advice(a) -> AdviceOut | None:
    return AdviceOut(short_g=a.short_g, message=a.message) if a else None


async def _day_out(session, plan: Plan, d: date) -> DayOut:
    return (await _days_out(session, plan, only=d))[0]


async def _own_meal(session, plan: Plan, meal_id: int) -> MealRow:
    meal = await session.get(MealRow, meal_id)
    if meal is None or meal.plan_id != plan.id:
        raise not_found("끼니를 찾을 수 없어요")
    return meal


async def _own_item(session, meal: MealRow, item_id: int) -> ItemRow:
    item = await session.get(ItemRow, item_id)
    if item is None or item.plan_meal_id != meal.id:
        raise not_found("메뉴를 찾을 수 없어요")
    return item


# ── 먹은 걸로 고치기 ─────────────────────────────────────────────────


@router.put("/{plan_id}/meals/{meal_id}", response_model=MealUpdateOut)
async def update_meal(
    plan_id: uuid.UUID,
    meal_id: int,
    body: MealUpdate,
    user: UserDep,
    session: SessionDep,
    env: PlanEnvDep,
) -> MealUpdateOut:
    plan = await _ready_plan(session, user, plan_id)
    meal = await _own_meal(session, plan, meal_id)
    new_items = None
    if body.items is not None:
        new_items = await _items_from(session, body.items)
        if body.state == "eaten":
            # 계획에 없던 메뉴를 먹었다고 직접 고르면 그 메뉴를 조금 더 좋아한다고 봐요.
            old = await session.execute(
                select(ItemRow.dish_id).where(ItemRow.plan_meal_id == meal.id)
            )
            old_ids = set(old.scalars())
            await taste_svc.learn(
                session,
                user.id,
                {
                    i.dish.id: EATEN_DELTA
                    for i in new_items
                    if i.dish.id > 0 and i.dish.id not in old_ids
                },
            )
    result = await svc.update_meal(
        session, plan, meal, body.state, new_items, catalog_loader=env.catalog_loader
    )
    await session.commit()
    return MealUpdateOut(
        day=await _day_out(session, plan, meal.date),
        shopping_changed=result.shopping_changed,
        replanned_from=result.replanned_from,
        lunchbox_gone=result.lunchbox_gone,
    )


@router.post("/{plan_id}/days/{day}/snack", response_model=DayOut)
async def add_snack(
    plan_id: uuid.UUID, day: date, user: UserDep, session: SessionDep, env: PlanEnvDep
) -> DayOut:
    """간식 더하기: 권고한 단백질을 채우는 간식을 그날 식단과 장보기에 넣어요."""
    plan = await _ready_plan(session, user, plan_id)
    loaded = await svc.add_snack(session, plan, day, catalog_loader=env.catalog_loader)
    if loaded is None:
        raise validation_error("더할 간식이 없어요")
    await session.commit()
    return await _day_out(session, plan, day)


@router.post("/{plan_id}/days/{day}/extras", response_model=DayOut)
async def add_extras(
    plan_id: uuid.UUID, day: date, body: ExtrasIn, user: UserDep, session: SessionDep
) -> DayOut:
    """식단에 없는 음식(간식·야식 등)을 그날 먹은 것에 더해요. 식단 메뉴는 바꾸지 않아요."""
    plan = await _ready_plan(session, user, plan_id)
    if not plan.start_date <= day < plan.start_date + timedelta(days=plan.days):
        raise not_found("이 식단에 없는 날이에요")
    if day > usage.today_kst():
        raise validation_error("아직 오지 않은 날에는 먹은 음식을 적을 수 없어요")
    if await extras_svc.count_on(session, user.id, day) + len(body.items) > extras_svc.MAX_PER_DAY:
        raise validation_error("하루에 적을 수 있는 음식 수를 넘었어요")
    await extras_svc.add_extras(
        session, user.id, day, body.slot_label.strip(), await _items_from(session, body.items)
    )
    await session.commit()
    return await _day_out(session, plan, day)


@router.delete("/{plan_id}/extras/{extra_id}", response_model=DayOut)
async def remove_extra(
    plan_id: uuid.UUID, extra_id: int, user: UserDep, session: SessionDep
) -> DayOut:
    plan = await _ready_plan(session, user, plan_id)
    row = await session.get(ExtraFood, extra_id)
    end = plan.start_date + timedelta(days=plan.days)
    if row is None or row.user_id != user.id or not plan.start_date <= row.date < end:
        raise not_found("기록을 찾을 수 없어요")
    day = row.date
    await session.delete(row)
    await session.commit()
    return await _day_out(session, plan, day)


async def _items_from(session, items) -> list[PlanItem]:
    out: list[PlanItem] = []
    dish_ids = [i.dish_id for i in items if not isinstance(i, CustomItemIn)]
    from app.planner.catalog import load_dishes

    dishes = await load_dishes(session, dish_ids)
    for n, i in enumerate(items):
        if isinstance(i, CustomItemIn):
            per = Macros(i.kcal, i.protein_g, i.carb_g, i.fat_g)
            dish = Dish(id=-(n + 1), name=i.custom_name, slot_role=svc.CUSTOM_ROLE, per_serving=per)
            out.append(PlanItem(dish=dish, portion=1.0, fixed=True))
        else:
            if i.dish_id not in dishes:
                raise validation_error(f"메뉴 {i.dish_id}을(를) 찾을 수 없어요")
            out.append(PlanItem(dish=dishes[i.dish_id], portion=round(i.portion, 1)))
    return out


# ── 바꾸기 ──────────────────────────────────────────────────────────


@router.get("/{plan_id}/meals/{meal_id}/alternatives", response_model=AlternativesOut)
async def get_alternatives(
    plan_id: uuid.UUID,
    meal_id: int,
    user: UserDep,
    session: SessionDep,
    env: PlanEnvDep,
    item_id: int,
    note: Annotated[str | None, Query(max_length=100)] = None,
) -> AlternativesOut:
    plan = await _ready_plan(session, user, plan_id)
    meal = await _own_meal(session, plan, meal_id)
    item = await _own_item(session, meal, item_id)
    if note and note.strip():
        # 메모가 있으면 AI를 부르니, 무료 바꾸기가 남았을 때만 해요.
        sub = await get_subscription(session, user.id)
        await usage.check_swap(session, user.id, is_premium(sub), is_dev_account(sub))
    alts = await svc.alternatives(env, session, plan, meal, item, note)
    await session.commit()
    return AlternativesOut(
        item_id=item.id,
        alternatives=[
            AlternativeOut(
                dish=_dish_out(a.dish),
                portion=a.portion,
                day_totals=_n(a.totals),
                within_tolerance=a.ok,
            )
            for a in alts
        ],
    )


def _dish_out(d: Dish) -> DishOut:
    return DishOut(
        id=d.id,
        name=d.name,
        slot_role=d.slot_role,
        cuisine=d.cuisine,
        serving_g=d.serving_g,
        per_serving=_n(d.per_serving),
    )


@router.post("/{plan_id}/meals/{meal_id}/swap", response_model=SwapOut)
async def swap(
    plan_id: uuid.UUID,
    meal_id: int,
    body: SwapIn,
    user: UserDep,
    session: SessionDep,
    env: PlanEnvDep,
) -> SwapOut:
    plan = await _ready_plan(session, user, plan_id)
    meal = await _own_meal(session, plan, meal_id)
    item = await _own_item(session, meal, body.item_id)
    sub = await get_subscription(session, user.id)
    counter = await usage.check_swap(session, user.id, is_premium(sub), is_dev_account(sub))
    dish = await svc.check_swap_dish(env, session, plan, meal, body.dish_id)
    if dish is None:
        raise validation_error("이 메뉴로는 바꿀 수 없어요")
    old_dish_id = item.dish_id
    _, changed = await svc.swap_item(session, plan, meal, item, dish)
    # 바꾸기로 뺀 메뉴는 조금 덜, 고른 메뉴는 조금 더 좋아한다고 봐요.
    deltas = {dish.id: SWAP_IN_DELTA}
    if old_dish_id:
        deltas[old_dish_id] = SWAP_OUT_DELTA
    await taste_svc.learn(session, user.id, deltas)
    counter.swaps += 1
    await session.commit()
    return SwapOut(day=await _day_out(session, plan, meal.date), shopping_changed=changed)


@router.get("/{plan_id}/next-leftovers", response_model=NextLeftoversOut)
async def next_leftovers(
    plan_id: uuid.UUID, user: UserDep, session: SessionDep
) -> NextLeftoversOut:
    """이 식단 끝난 다음 날부터 이어서 만들 때 넘겨 쓸 남은 재료 ("이어서 만들기" 안내에 써요)."""
    plan = await _ready_plan(session, user, plan_id)
    start = plan.start_date + timedelta(days=PLAN_DAYS.get(plan.period, 7))
    carried = await svc.leftovers_from(session, plan, start)
    merged: dict[str, LeftoverOut] = {}
    for c in carried:
        name = buy_label(c.name)
        old = merged.get(name)
        merged[name] = LeftoverOut(
            name=name,
            grams=round((old.grams if old else 0.0) + c.grams, 1),
            last_day=max(old.last_day, c.last_day) if old else c.last_day,
        )
    items = sorted(merged.values(), key=lambda i: -i.grams)
    return NextLeftoversOut(start_date=start, items=items)


# ── 장보기 ──────────────────────────────────────────────────────────


@router.get("/{plan_id}/shopping-list", response_model=ShoppingListOut)
async def shopping_list(plan_id: uuid.UUID, user: UserDep, session: SessionDep) -> ShoppingListOut:
    plan = await _ready_plan(session, user, plan_id)
    aisles = await svc.aisle_names(session)
    rows = await session.execute(
        select(ShoppingItem, Food.name_ko, Food.is_pantry, Food.aisle_code)
        .join(Food, Food.id == ShoppingItem.food_id)
        .where(ShoppingItem.plan_id == plan.id)
        .order_by(ShoppingItem.week_index, Food.name_ko)
    )
    rows = rows.all()
    units: dict[int, list[BuyUnit]] = defaultdict(list)
    for pu in (
        await session.execute(
            select(PurchaseUnit).where(PurchaseUnit.food_id.in_({r.food_id for r, *_ in rows}))
        )
    ).scalars():
        units[pu.food_id].append(BuyUnit(pu.label, pu.grams))
    weeks: dict[int, dict] = defaultdict(
        lambda: {"aisles": defaultdict(list), "pantry": [], "buys": []}
    )
    prices = food_prices()
    # 사용자가 고른 기본 재료(설정)가 있으면 그걸로, 없으면 기본 목록(foods.is_pantry)
    profile = await session.get(Profile, user.id)
    my_pantry = (
        None if profile is None or profile.pantry_food_ids is None else set(profile.pantry_food_ids)
    )
    for row, name, default_pantry, food_aisle in rows:
        pantry = default_pantry if my_pantry is None else row.food_id in my_pantry
        life = shelf_life(name, food_aisle)
        shown = buy_label(name)
        need_text, leftover_text = piece_texts(
            piece_of(units[row.food_id]), row.need_g, row.leftover_g
        )
        out = ShoppingItemOut(
            id=row.id,
            food_id=row.food_id,
            name=shown,
            need_g=row.need_g,
            buy_label=row.buy_label,
            buy_qty=row.buy_qty,
            leftover_g=row.leftover_g,
            checked=row.checked,
            status=row.status,
            minor=not pantry and row.need_g < MINOR_NEED_G,
            carried_until=last_usable_day(row.bought_on, life) if row.bought_on else None,
            keep_tip=None if pantry else keep_tip(life),
            buy_text=None if pantry else buy_text(row.buy_label, row.buy_qty, row.need_g),
            need_text=need_text,
            leftover_text=leftover_text,
        )
        w = weeks[row.week_index]
        if not pantry and row.bought_on is None and row.status != "not_needed":
            grams = row.need_g + (row.leftover_g or 0.0)
            w["buys"].append((shown, grams))
            if shown in prices:
                out.price_won = round_won(prices[shown] * grams / 100)
        if pantry:
            w["pantry"].append(out)
        else:
            w["aisles"][row.aisle_code].append(out)
    costs = {wi: buying_cost(w["buys"]) for wi, w in weeks.items()}
    return ShoppingListOut(
        plan_id=plan.id,
        weeks=[
            ShoppingWeek(
                week_index=wi,
                cost_won=c.won if (c := costs[wi]) else None,
                cost_missing=list(c.missing) if c else [],
                aisles=[
                    AisleGroup(
                        aisle_code=code,
                        aisle_name=aisles.get(code, (code, 99))[0],
                        items=items,
                    )
                    for code, items in sorted(
                        w["aisles"].items(), key=lambda kv: aisles.get(kv[0], (kv[0], 99))[1]
                    )
                ],
                pantry=w["pantry"],
            )
            for wi, w in sorted(weeks.items())
        ],
    )


@router.patch("/{plan_id}/shopping-list/items/{item_id}", status_code=204)
async def check_item(
    plan_id: uuid.UUID, item_id: int, body: CheckIn, user: UserDep, session: SessionDep
) -> Response:
    plan = await _own_plan(session, user, plan_id)
    row = await session.get(ShoppingItem, item_id)
    if row is None or row.plan_id != plan.id:
        raise not_found("장보기 항목을 찾을 수 없어요")
    row.checked = body.checked
    if row.bought_on is not None and not body.checked:
        # 앞 식단에서 넘겨받은 재료가 집에 없다고 하면, 새로 살 줄로 다시 계산해요.
        row.bought_on = None
        row.leftover_g = None
        await svc.sync_shopping(session, plan, {row.week_index})
    await session.commit()
    return Response(status_code=204)


# ── 냉장고 (B안: 짐작) ──────────────────────────────────────────────


@router.get("/{plan_id}/fridge", response_model=FridgeOut)
async def get_fridge(plan_id: uuid.UUID, user: UserDep, session: SessionDep) -> FridgeOut:
    plan = await _ready_plan(session, user, plan_id)
    items = await svc.fridge(session, plan, usage.today_kst())
    return FridgeOut(
        plan_id=plan.id,
        items=[
            FridgeItemOut(
                food_id=f.food_id,
                name=buy_label(f.name),
                aisle_code=f.aisle_code,
                plenty=f.plenty,
                use_first=f.use_first,
                freezable=f.frozen_ok,
            )
            for f in items
        ],
    )


@router.patch("/{plan_id}/fridge/{food_id}", status_code=204)
async def mark_fridge(
    plan_id: uuid.UUID, food_id: int, body: FridgeMark, user: UserDep, session: SessionDep
) -> Response:
    plan = await _ready_plan(session, user, plan_id)
    if not await svc.mark_gone(session, plan, food_id, body.gone, usage.today_kst()):
        raise not_found("냉장고에 없는 재료예요")
    await session.commit()
    return Response(status_code=204)
