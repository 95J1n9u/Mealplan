"""AI가 메뉴를 고르고 서버가 검사·양 맞추기를 하는 식단 만들기 (generator = llm).

순서: 프롬프트 → Claude(구조화 출력) → 검사
→ 걸린 끼니만 규칙 선택기로 다시 채우기 → 하루씩 양 맞추기.
호출이 실패하거나(시간 초과, 거절, 형식 오류 등) 통과한 끼니가 하나도 없으면
식단 전체를 규칙 선택기로 만들고 generator = rules로 표시해요. AI 메뉴로 목표를 못 맞춘 날은
메뉴를 바꿔 보고, 그래도 안 되면 그날을 규칙 선택기로 다시 짜요.
"""

import asyncio
import random
from collections import Counter
from dataclasses import dataclass, field
from datetime import date, timedelta
from itertools import combinations

from app.planner import llm as llm_mod
from app.planner.candidates import by_role
from app.planner.combo import day_repeat, feature_foods, meal_cuisine
from app.planner.llm import LLMClient, LLMResult
from app.planner.llm_prompt import (
    SWAP_SYSTEM,
    AlternativePick,
    WeekPick,
    WeekRequest,
    build_swap_message,
    build_system_prompt,
    build_user_message,
    core_food_menus,
)
from app.planner.optimizer import Choice
from app.planner.rule_picker import RulePicker, veg_sides
from app.planner.taste import Taste, taste_ids
from app.planner.templates import BREAKFAST_LABEL, PLAIN_RICE_TAG, day_template
from app.planner.types import (
    NEED_STEW,
    Dish,
    MealPrep,
    PlanDay,
    PlanItem,
    PlanMeal,
    SlotNeeds,
    Targets,
    fits,
    is_stew,
)
from app.planner.validator import Issue, ValidatedWeek, validate_week
from app.planner.week import (
    DAY_ATTEMPTS,
    SlotItems,
    WeekPlan,
    _score,
    basket_dishes,
    carry_prep,
    day_rice,
    plan_days,
    plan_days_with_basket,
    slot_needs,
    solve_day_with_boost,
)

# SDK 제한 시간(30초) × 재시도까지 기다리지 않도록 전체 호출에도 30초를 걸어요.
CALL_TIMEOUT_S = 30.0


@dataclass
class AiWeekResult:
    plan: WeekPlan
    call: LLMResult[WeekPick] | None
    validation: ValidatedWeek | None = None
    # 규칙 식단으로 넘어간 까닭 (llm_failed:<상태>, too_many_invalid,
    # targets_missed). AI 식단이면 None
    fallback_reason: str | None = None
    issues: list[Issue] = field(default_factory=list)


async def plan_week_ai(
    llm: LLMClient,
    *,
    catalog: list[Dish],
    allowed: list[Dish],
    targets: Targets,
    meals_per_day: int,
    start_date: date,
    seed: int,
    days: int = 7,
    banned_allergens: tuple[str, ...] = (),
    cuisines: tuple[str, ...] = (),
    recent_ids: tuple[int, ...] = (),
    leftover_foods: tuple[str, ...] = (),
    request_note: str = "",
    fixed: SlotItems | None = None,
    prep: MealPrep | None = None,
    lunchbox: bool = False,
    prefer_easy: bool = False,
    goal: str | None = None,
    taste: Taste | None = None,
    start_stock: dict[str, list[tuple[int, float]]] | None = None,
    use_basket: bool = False,
    solo: bool = False,
    full: list[Dish] | None = None,
    timeout_s: float = CALL_TIMEOUT_S,
) -> AiWeekResult:
    """catalog는 검수된 메뉴 전체(캐시되는 시스템 프롬프트용),
    allowed는 이 사용자가 쓸 수 있는 메뉴예요. full은 최근 먹어서 쉬는 메뉴까지 든 전체이고,
    규칙 선택기로 대신 짤 때 목표를 못 맞춘 날에만 써요.

    use_basket이면 이번 주 장바구니(planner/basket.py) 재료로 만들 수 있는 메뉴 안에서만
    고르게 해요. 그 밖의 메뉴를 고른 끼니는 검사에서 걸려 장바구니 메뉴로 다시 채워요.
    """
    fixed = fixed or {}
    picks = allowed
    if use_basket:
        picks = basket_dishes(
            allowed,
            meals_per_day,
            seed,
            days,
            recent_ids=recent_ids,
            prep=prep,
            lunchbox=lunchbox,
            prefer_easy=prefer_easy,
            goal=goal,
            taste=taste,
            start_keys=(start_stock or {}).keys(),
            full=full,
            solo=solo,
        )
    slots = day_template(meals_per_day)
    dates = [start_date + timedelta(days=i) for i in range(days)]
    allowed_ids = {d.id for d in allowed}
    request = WeekRequest(
        dates=dates,
        slots=slots,
        targets=targets,
        banned_dish_ids=[d.id for d in catalog if d.id not in allowed_ids],
        fixed_slots={(dates[di], si) for di, si in fixed},
        avoid_recent_dish_ids=list(recent_ids),
        leftover_foods=list(leftover_foods),
        request_note=request_note,
        cuisines=list(cuisines),
        lunchbox=lunchbox,
        easy_cooking=prefer_easy,
        solo=solo,
        goal=goal,
        taste_like=taste_ids(taste, liked=True),
        taste_avoid=taste_ids(taste, liked=False),
        basket=picks if use_basket else [],
        core_food_menus=core_food_menus(picks),
    )

    def rules(reason: str, call, validation=None) -> AiWeekResult:
        plan = (plan_days_with_basket if use_basket else plan_days)(
            allowed,
            targets,
            meals_per_day,
            start_date,
            seed,
            days,
            recent_ids,
            fixed=fixed,
            prep=prep,
            lunchbox=lunchbox,
            prefer_easy=prefer_easy,
            goal=goal,
            taste=taste,
            start_stock=start_stock,
            solo=solo,
            full=full,
        )
        issues = validation.issues if validation else []
        return AiWeekResult(plan, call, validation, fallback_reason=reason, issues=issues)

    call = await _call(
        llm, build_system_prompt(catalog), build_user_message(request), WeekPick, timeout_s
    )
    if not call.ok:
        return rules(f"llm_failed:{call.status}", call)
    assert call.parsed is not None

    validation = validate_week(
        call.parsed,
        dates=dates,
        slots=slots,
        allowed={d.id: d for d in picks},
        banned_allergens=banned_allergens,
        fixed={k: [i.dish for i in items] for k, items in fixed.items()},
        lunchbox=lunchbox,
        catalog={d.id: d for d in catalog},
        solo=solo,
    )
    if validation.too_many_failed:
        return rules("too_many_invalid", call, validation)

    plan = _assemble(
        validation,
        picks,
        targets,
        slots,
        dates,
        seed,
        recent_ids,
        fixed,
        prep,
        lunchbox,
        prefer_easy,
        goal,
        taste,
        start_stock,
        solo,
        veg_pool=allowed,
    )
    if _missed(plan):
        # AI 메뉴로 목표를 못 맞춘 날이 남았는데 규칙 식단은 다 맞추면 그걸 써요 (목표가 먼저)
        other = rules("targets_missed", call, validation)
        if not _missed(other.plan):
            return other
    return AiWeekResult(plan, call, validation, issues=validation.issues)


def _missed(plan: WeekPlan) -> int:
    return sum(not day.within_tolerance for day in plan.days)


async def pick_alternatives(
    llm: LLMClient, current: Dish, note: str, candidates: list[Dish], k: int = 3
) -> tuple[list[Dish], LLMResult[AlternativePick]]:
    """바꾸기 메모가 있을 때: 규칙 선택기가 만든 후보(최대 40개) 중 AI가 3개를 골라요.

    후보 밖의 번호는 버리고, 모자라면 후보 순서대로 채워요. 호출이 실패하면 후보 앞쪽 3개예요.
    """
    candidates = candidates[:40]
    call = await _call(
        llm,
        SWAP_SYSTEM,
        build_swap_message(current, note, candidates),
        AlternativePick,
        CALL_TIMEOUT_S,
        cache_system=False,
    )
    by_id = {d.id: d for d in candidates}
    picked: list[Dish] = []
    if call.ok and call.parsed is not None:
        for i in call.parsed.dish_ids:
            if i in by_id and by_id[i] not in picked:
                picked.append(by_id[i])
    for d in candidates:
        if len(picked) >= k:
            break
        if d not in picked:
            picked.append(d)
    return picked[:k], call


async def _call(llm, system, user, schema, timeout_s, cache_system=True) -> LLMResult:
    try:
        return await asyncio.wait_for(
            llm.complete(system, user, schema, cache_system=cache_system), timeout_s
        )
    except TimeoutError:
        return LLMResult(
            status=llm_mod.TIMEOUT, model=llm.model, latency_ms=round(timeout_s * 1000)
        )


def _assemble(
    validation: ValidatedWeek,
    allowed: list[Dish],
    targets: Targets,
    slots,
    dates: list[date],
    seed: int,
    recent_ids: tuple[int, ...],
    fixed: SlotItems,
    prep: MealPrep | None = None,
    lunchbox: bool = False,
    prefer_easy: bool = False,
    goal: str | None = None,
    taste: Taste | None = None,
    start_stock: dict[str, list[tuple[int, float]]] | None = None,
    solo: bool = False,
    veg_pool: list[Dish] | None = None,
) -> WeekPlan:
    """통과한 AI 끼니는 메뉴를 그대로 두고 양만 맞춰요. 걸린 끼니는 규칙 선택기 후보로 채워요.

    밀프렙이면 묶음 첫날의 반복 끼니를 다른 날에 그대로 넣어요 (그 자리의 AI 메뉴는 버려요).
    끼니 조건(아침, 도시락 점심, 밀프렙 반복 끼니의 냉동 추천)에 안 맞는 메뉴가 있으면 그 끼니는
    조건에 맞는 메뉴로 다시 채워요. veg_pool은 장바구니로 좁히기 전 메뉴예요 (어울리는 채소 반찬이
    장바구니에 없을 때만 써요).
    """
    fixed = dict(fixed)
    picker = RulePicker(
        by_role(allowed),
        random.Random(seed),
        recent_ids,
        prefer_easy=prefer_easy,
        goal=goal,
        taste=taste,
        start_stock=start_stock,
        days=len(dates),
        solo=solo,
    )
    picker.veg_pool = veg_sides(veg_pool or [])
    # 다시 채울 때 한 주 2번 제한을 지키도록 AI 메뉴와 고정 메뉴를 먼저 세어 둬요.
    for (di, _si), dishes in validation.accepted.items():
        picker.commit_dishes(dishes, day=di)
    for (di, _si), items in fixed.items():
        picker.commit_dishes((i.dish for i in items), day=di)
    failed = set(validation.failed)

    out = []
    for di in range(len(dates)):
        template = [
            PlanMeal(slot_index=si, label=s.label, kcal_share=s.kcal_share)
            for si, s in enumerate(slots)
        ]
        items: dict[int, list[PlanItem]] = {}
        needs = slot_needs(slots, di, len(dates), prep, lunchbox)
        fixed_ids = {i.dish.id for (d, _), its in fixed.items() if d == di for i in its}
        refill = [si for si in range(len(slots)) if (di, si) in failed and (di, si) not in fixed]
        for si in range(len(slots)):
            if (di, si) in fixed:
                items[si] = fixed[(di, si)]
            elif (di, si) in validation.accepted:
                # 밀프렙 반복 메뉴와 같은 날 겹치는 AI 메뉴는 빼요. 끼니가 비면 다시 채워요.
                kept = [d for d in validation.accepted[(di, si)] if d.id not in fixed_ids]
                if not all(fits(d, needs[si]) for d in kept):
                    kept = []
                if kept:
                    items[si] = [PlanItem(dish=d) for d in kept]
                else:
                    refill.append(si)

        # 이날 AI 메뉴는 바뀔 수 있으니 세어 둔 횟수를 되돌리고, 다 정한 뒤에 다시 세요.
        counted = [d for si in range(len(slots)) for d in validation.accepted.get((di, si), [])]
        for dish in counted:
            picker.forget_dish(dish, di)
        # 다시 채우는 끼니의 밥도 이날 AI·고정 끼니의 밥과 같게 해요.
        picker.start_day(day_rice(items[si] for si in sorted(items)))
        best = None
        choices: list[Choice] = []
        for _attempt in range(DAY_ATTEMPTS if refill else 1):
            choices = [c for si in refill for c in picker.propose_meal(slots[si], si, needs[si])]
            day, objective = solve_day_with_boost(picker, template, items, choices, targets, needs)
            score = (0 if day.within_tolerance else 1, objective)
            if best is None or score < best[0]:
                best = (score, day)
            if day.within_tolerance:
                break
        assert best is not None
        # AI 메뉴는 검사에서 겹침을 고쳤지만, 목표를 맞추려고 더한 메뉴가 겹칠 수 있어요
        repeated = best[1] if best[1].within_tolerance and _repeats(picker, best[1]) else None
        if repeated is not None or not best[1].within_tolerance:
            # 메뉴는 1인분 고정이라 AI가 고른 그대로는 목표를 못 맞추는 날이 있어요.
            # AI 메뉴를 되도록 두고, 꼭 필요한 메뉴만 같은 역할의 다른 메뉴로 바꿔 봐요.
            free = [si for si in range(len(slots)) if (di, si) not in fixed]
            keep = {si: its for si, its in items.items() if si not in free}
            # 겹침·채소를 지키며 바꾸기 → 규칙 선택기가 이날을 처음부터 짜기 → 목표만 보고 바꾸기.
            # 겹친 하루는 받아 두기만 하고, 끝까지 안 겹치는 답이 없을 때 써요. 목표만 보는 풀이는
            # 규칙 선택기보다 몇 배 느려서 맨 뒤예요.
            for how in ("swap", "rules", "swap_hard"):
                if how == "rules":
                    day, objective = _rule_day(picker, slots, keep, targets, needs, veg_pool)
                elif how == "swap_hard" and repeated is not None:
                    break
                else:
                    swaps = _swap_choices(picker, items, free, refill, needs, choices_of=choices)
                    hard = how == "swap_hard"
                    day, objective = solve_day_with_boost(
                        picker, template, keep, swaps, targets, needs, allow_hard=hard, quick=True
                    )
                if not day.within_tolerance:
                    continue
                best = ((0, objective), day)
                if not _repeats(picker, day):
                    repeated = None
                    break
                repeated = repeated or day
            if repeated is not None:
                best = ((0, 0.0), repeated)
        day = best[1]
        # AI가 고른 메뉴의 재료는 이미 썼다고 쳤으니 횟수만 다시 세고, 새로 들어간 메뉴(다시 채운
        # 끼니, 단백질 보충)는 재료까지 더해요. 고정 메뉴는 이미 셌어요.
        ai_ids = {d.id for d in counted}
        for meal in day.meals:
            if (di, meal.slot_index) in fixed:
                continue
            for item in meal.items:
                if item.dish.id in ai_ids:
                    picker.count_dish(item.dish, di)
                else:
                    picker.commit_dishes([item.dish])
        picker.note_day(day.meals)
        carry_prep(fixed, prep, di, len(dates), day)
        out.append(day)
    return WeekPlan(
        start_date=dates[0], days=out, generator="llm", refilled=sorted(validation.failed)
    )


def _repeats(picker: RulePicker, day: PlanDay) -> bool:
    """점심·저녁 메뉴가 서로 단조롭게 겹치거나, 주재료가 이번 식단에 너무 자주 나오는지."""
    meals = [
        [i.dish for i in m.items if not i.fixed]
        for m in day.meals
        if m.label != BREAKFAST_LABEL and not m.label.endswith("간식")
    ]
    if any(day_repeat(a, b) for m1, m2 in combinations(meals, 2) for a in m1 for b in m2):
        return True
    today = Counter(f for m in meals for d in m for f in feature_foods(d))
    # 오늘 것까지 세면 자기 자신도 들어가서, 허용 횟수를 넘은 재료만 걸려요
    return any(picker.food_over(d, today) > 1 for m in meals for d in m)


def _rule_day(
    picker: RulePicker,
    slots,
    keep: dict[int, list[PlanItem]],
    targets: Targets,
    needs: SlotNeeds,
    wide: list[Dish] | None,
) -> tuple[PlanDay, float]:
    """고정한 끼니(keep)만 두고 하루를 규칙 선택기로 짜요. 장바구니로 안 되면 모든 메뉴에서요."""
    basket = picker.by_role
    best: tuple[tuple, PlanDay, float] | None = None
    try:
        for pool in (basket, by_role(wide) if wide else basket):
            picker.by_role = pool
            for attempt in range(DAY_ATTEMPTS):
                picker.spread_families = attempt == 0
                meals, choices = picker.propose_day(slots, needs)
                choices = [c for c in choices if c.meal_index not in keep]
                day, objective = solve_day_with_boost(
                    picker, meals, keep, choices, targets, needs, attempt == DAY_ATTEMPTS - 1
                )
                score = _score(day, objective)
                if best is None or score < best[0]:
                    best = (score, day, objective)
                if day.within_tolerance:
                    return day, objective
    finally:
        picker.by_role = basket
        picker.spread_families = True
    assert best is not None
    return best[1], best[2]


def _has_main(dishes: list[Dish]) -> bool:
    return any(d.slot_role in ("main", "one_dish") for d in dishes)


def _swap_choices(
    picker: RulePicker,
    items: dict[int, list[PlanItem]],
    free: list[int],
    refill: list[int],
    needs: SlotNeeds,
    choices_of: list[Choice],
) -> list[Choice]:
    """AI가 고른 메뉴마다 그대로 두거나(KEEP_BONUS) 같은 역할의 다른 메뉴로 바꾸는 자리."""
    out = [c for c in choices_of if c.meal_index in refill]
    ai_ids = {i.dish.id for its in items.values() for i in its}
    for si in free:
        dishes = [i.dish for i in items.get(si, [])]
        cuisine = next((c for d in dishes if (c := meal_cuisine(d))), None)
        picker.meal_cuisines[si] = cuisine
        # 주반찬 없이 "밥 + 찌개"인 끼니의 찌개는 빼지 않고, 든든한 찌개끼리만 바꿔요
        stew = [d for d in dishes if is_stew(d)] if not _has_main(dishes) else []
        for dish in dishes:
            if PLAIN_RICE_TAG in dish.tags:
                out.append(Choice(si, [dish], True))
                continue
            others = [
                d
                for d in picker.sample_role(
                    dish.slot_role,
                    needs[si] | {NEED_STEW} if dish in stew else needs[si],
                    cuisine,
                )
                if d.id not in ai_ids and PLAIN_RICE_TAG not in d.tags
            ]
            costs = {d.id: picker.feature_cost(d) for d in others}
            required = dish.slot_role in ("main", "one_dish") or dish in stew
            out.append(Choice(si, [dish, *others], required, costs, keep=dish.id))
    return out
