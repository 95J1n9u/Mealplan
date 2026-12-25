"""AI 없이 규칙 선택기 + 최적화로 여러 날 식단을 만들어요 (generator = rules).

하루마다 그날의 기본 밥 하나를 정하고(고정한 끼니에 밥이 있으면 그 밥),
선택기가 끼니 자리별 후보를 내고, 최적화가 메뉴와 양을 같이 골라요.
허용 오차를 못 맞추면 단백질 보충 자리를 더해 다시 풀고, 그래도 안 되면 후보를 새로 뽑아
몇 번 더 해 본 뒤 가장 가까운 날을 써요.

재료를 적게 사도록 plan_days_with_basket은 이번 주 장바구니(planner/basket.py)를 먼저 정하고
그 재료로 만들 수 있는 메뉴 안에서 짜요. 하루 목표를 못 맞추면 장바구니를 넓혀 다시 짜요.

AI가 고른 식단(planner/ai_week.py)도 하루 풀기는 여기 `solve_day_with_boost`를 같이 써요.
"""

import math
import random
import time
from collections.abc import Callable, Iterable
from dataclasses import dataclass, field, replace
from datetime import date, timedelta

from app.planner.basket import (
    LONG_DAYS,
    MIN_FAMILIES,
    MIN_FAMILIES_LONG,
    basket_needs,
    low_use_keys,
    pick_basket,
)
from app.planner.candidates import by_role
from app.planner.optimizer import Choice, solve_day, target_miss
from app.planner.polish import polish_day
from app.planner.quality import day_flaws
from app.planner.rule_picker import CANDIDATES_PER_CHOICE, RulePicker, veg_sides
from app.planner.taste import Taste
from app.planner.templates import (
    PLAIN_RICE_TAG,
    SlotSpec,
    day_template,
    label_needs,
)
from app.planner.types import (
    NEED_FREEZER,
    Dish,
    MealPrep,
    PlanDay,
    PlanItem,
    PlanMeal,
    SlotNeeds,
    Targets,
    new_shop_keys,
)

DAY_ATTEMPTS = 3
# 목표를 맞춘 하루에 흠이 있을 때 후보를 새로 뽑아 짜 보는 횟수 (첫 번까지 세요)
GOOD_TRIES = 2
# 하루를 견줄 때 새로 사는 재료 하나의 값 (흠 1 = 반찬 하나 더)
NEW_KEY_FLAW = 0.15
# 조금만 쓰는 재료를 뺀 식단이 이만큼까지 흠이 많아져도 그 식단을 써요
TRIM_FLAWS = 1.0
# 장바구니를 이만큼씩 넓혀 봐요. None은 장바구니 없이 모든 메뉴로 짜요.
# 목표를 못 맞춘 날은 그날만 모든 메뉴에서 다시 골라서(plan_days의 wide), 넓히기는 한 번이면 돼요.
BASKET_SCALES: tuple[float | None, ...] = (1.0, 1.5)

# (날짜 번호, 끼니 번호) → 그 끼니의 항목
SlotItems = dict[tuple[int, int], list[PlanItem]]


@dataclass
class WeekPlan:
    start_date: date
    days: list[PlanDay]
    generator: str = "rules"
    # AI가 고른 끼니 중 검사에 걸려 규칙 선택기로 다시 채운 끼니 (날짜 번호, 끼니 번호)
    refilled: list[tuple[int, int]] = field(default_factory=list)

    def date_of(self, index: int) -> date:
        return self.start_date + timedelta(days=index)


def plan_days(
    candidates: list[Dish],
    targets: Targets,
    meals_per_day: int,
    start_date: date,
    seed: int,
    days: int = 7,
    recent_ids: tuple[int, ...] = (),
    attempts: int = DAY_ATTEMPTS,
    fixed: SlotItems | None = None,
    prep: MealPrep | None = None,
    lunchbox: bool = False,
    prefer_easy: bool = False,
    goal: str | None = None,
    taste: Taste | None = None,
    start_stock: dict[str, list[tuple[int, float]]] | None = None,
    solo: bool = False,
    wide: list[Dish] | None = None,
    full: list[Dish] | None = None,
    swap_from: list[Dish] | None = None,
) -> WeekPlan:
    """fixed에 있는 끼니(고정한 끼니)는 그대로 두고 나머지만 채워요.

    solo(1인 가구)면 한 끼 구성을 줄이고, 다음 날 점심은 전날 저녁 만들 때 같이 만들 수 있게
    같은 주재료의 다른 요리를 골라요 (RulePicker.together_weight). 메뉴를 그대로 넘기지는 않아요.

    prep(밀프렙)이 있으면 묶음 첫날의 반복 끼니를 냉동 추천 메뉴로 채우고,
    묶음의 다른 날에 고정 끼니로 넣어요. 아침에는 아침에 맞는 메뉴만, lunchbox면 점심에는
    도시락으로 싸기 좋은 메뉴만 넣어요. prefer_easy면 쉬운 메뉴를 훨씬 자주 골라요.
    goal(목표 방향)이 있으면 그 용도 메뉴를, taste(입맛)가 있으면 좋아하는 메뉴를 더 자주 골라요.
    wide(장바구니로 좁히기 전 메뉴 전체)가 있으면, 장바구니 메뉴로 목표를 못 맞춘 날만 그 안에서
    다시 골라요 (다른 날은 장바구니를 지켜요). full(최근 먹어서 쉬는 메뉴까지 든 전체,
    candidates.drop_resting)이 있으면, 그래도 못 맞춘 날만 쉬는 메뉴까지 풀어서 다시 골라요
    (단백질 목표가 높으면 메뉴가 모자라요).
    start_stock(앞 식단에서 남은 재료)이 있으면 그 재료를 쓰는 메뉴를 앞쪽 날에 먼저 골라요.
    swap_from(없으면 wide)은 다 짠 하루에서 한두 메뉴를 바꿔 볼 때 보는 메뉴예요 (polish.py).
    """
    fixed = dict(fixed or {})
    specs = day_template(meals_per_day)
    picker = RulePicker(
        by_role(candidates),
        random.Random(seed),
        recent_ids,
        prefer_easy=prefer_easy,
        goal=goal,
        taste=taste,
        start_stock=start_stock,
        days=days,
        solo=solo,
        recent_pool=full or wide,
    )
    picker.veg_pool = veg_sides(wide or [])
    picker.swap_pool = by_role(swap_from or wide or [])
    # 목표를 못 맞춘 날에 차례로 넓혀 볼 메뉴 묶음
    pools = [picker.by_role]
    if wide is not None:
        pools.append(by_role(wide))
    if full is not None and len(full) > len(wide if wide is not None else candidates):
        pools.append(by_role(full))  # 쉬는 메뉴가 없으면 앞 묶음과 같으니 다시 풀지 않아요
    out: list[PlanDay] = []
    for d in range(days):
        day_fixed = {s: items for (di, s), items in fixed.items() if di == d}
        needs = slot_needs(specs, d, days, prep, lunchbox)
        picker.start_day(day_rice(day_fixed.values()))
        day = build_day(picker, specs, needs, day_fixed, targets, pools, attempts)
        picker.commit_day(day.meals)
        picker.note_day(day.meals)
        carry_prep(fixed, prep, d, days, day)
        out.append(day)
    return WeekPlan(start_date=start_date, days=out)


def build_day(
    picker: RulePicker,
    specs: tuple[SlotSpec, ...],
    needs: SlotNeeds,
    items: dict[int, list[PlanItem]],
    targets: Targets,
    pools: list[dict[str, list[Dish]]],
    attempts: int = DAY_ATTEMPTS,
    propose: Callable[[], tuple[list[PlanMeal], list[Choice]]] | None = None,
    score: Callable[[PlanDay, float], tuple] | None = None,
    ok_flaws: float = 0.0,
    quick: bool = False,
) -> PlanDay:
    """규칙 선택기로 하루를 짜요. items(고정한 끼니)는 그대로 둬요.

    목표를 맞춘 답에 흠(planner/quality.py)이 있으면 후보를 새로 뽑아 GOOD_TRIES번까지 더 짜 보고
    가장 흠이 적은 답을 써요. 목표를 못 맞추면 같은 단백질(닭가슴살 등)을 또 써도 되게 풀고
    (단백질 목표가 아주 높으면 그래야 맞아요), 그래도 안 되면 다음 메뉴 묶음(pools)으로 넓혀요.
    propose(자리마다 후보), score(하루 견주기)는 AI 메뉴를 바꿔 볼 때 바꿔 끼워요 (ai_week).
    """
    propose = propose or (lambda: picker.propose_day(specs, needs))
    score = score or (lambda day, objective: day_score(picker, day, objective))
    best: tuple[tuple, PlanDay] | None = None
    basket = picker.by_role
    try:
        for n, pool in enumerate(pools):
            picker.by_role = pool
            tries = [(True, False)] * (GOOD_TRIES if n == 0 else 1)
            tries += [(False, i == attempts - 2) for i in range(attempts - 1)]
            for spread, hard in tries:
                # 목표를 맞춘 답이 있으면 조건을 더 풀지 않고, 흠 고치기도 시간 안에서만 해요
                met = best is not None and best[1].within_tolerance
                if met and (not spread or time.monotonic() > picker.polish_until):
                    break
                picker.spread_families = spread
                meals, choices = propose()
                choices = [c for c in choices if c.meal_index not in items]
                day, objective = solve_day_with_boost(
                    picker, meals, items, choices, targets, needs, allow_hard=hard, quick=quick
                )
                key, day = polish_day(picker, day, objective, needs, score)
                if best is None or key < best[0]:
                    best = (key, day)
                if day.within_tolerance and day.flaws <= ok_flaws:
                    return best[1]
            if best is not None and best[1].within_tolerance:
                break
    finally:
        picker.spread_families = True
        picker.by_role = basket
    assert best is not None
    return best[1]


def basket_dishes(
    candidates: list[Dish],
    meals_per_day: int,
    seed: int,
    days: int = 7,
    scale: float = 1.0,
    recent_ids: tuple[int, ...] = (),
    prep: MealPrep | None = None,
    lunchbox: bool = False,
    prefer_easy: bool = False,
    goal: str | None = None,
    taste: Taste | None = None,
    start_keys: Iterable[str] = (),
    full: list[Dish] | None = None,
    solo: bool = False,
) -> list[Dish]:
    """이번 주 장바구니 재료로 만들 수 있는 메뉴 (AI 식단도 이 안에서 골라요).

    full: 쉬는 메뉴까지 든 전체. 최근 메뉴의 재료를 찾아볼 때만 써요.
    """
    specs = day_template(meals_per_day)
    picker = RulePicker(
        by_role(candidates),
        random.Random(seed),
        recent_ids,
        prefer_easy=prefer_easy,
        goal=goal,
        taste=taste,
        recent_pool=full,
    )
    needs = [slot_needs(specs, d, days, prep, lunchbox) for d in range(days)]
    _, dishes = pick_basket(
        candidates,
        picker,
        basket_needs(specs, needs, days, scale, goal, solo),
        random.Random(seed),
        start_keys,
        min_families=MIN_FAMILIES_LONG if days >= LONG_DAYS else MIN_FAMILIES,
    )
    return dishes


def plan_days_with_basket(
    candidates: list[Dish],
    targets: Targets,
    meals_per_day: int,
    start_date: date,
    seed: int,
    days: int = 7,
    recent_ids: tuple[int, ...] = (),
    fixed: SlotItems | None = None,
    prep: MealPrep | None = None,
    lunchbox: bool = False,
    prefer_easy: bool = False,
    goal: str | None = None,
    taste: Taste | None = None,
    start_stock: dict[str, list[tuple[int, float]]] | None = None,
    solo: bool = False,
    full: list[Dish] | None = None,
) -> WeekPlan:
    """장바구니를 먼저 정하고 짜요. 하루 목표를 다 맞출 때까지 장바구니를 넓혀요.

    full: 최근 먹어서 쉬는 메뉴까지 든 전체 (plan_days).

    다 맞춘 식단에서 판매 단위로 사서 조금만 쓰는 재료(basket.low_use_keys)가 있으면 그 재료를
    쓰는 메뉴를 빼고 한 번 더 짜서, 그래도 목표를 다 맞추면 그 식단을 써요.
    """
    best: tuple[int, WeekPlan, list[Dish]] | None = None
    for scale in BASKET_SCALES:
        pool = candidates
        if scale is not None:
            pool = basket_dishes(
                candidates,
                meals_per_day,
                seed,
                days,
                scale,
                recent_ids,
                prep,
                lunchbox,
                prefer_easy,
                goal,
                taste,
                start_keys=(start_stock or {}).keys(),
                full=full,
                solo=solo,
            )
        week = plan_days(
            pool,
            targets,
            meals_per_day,
            start_date,
            seed,
            days,
            recent_ids,
            fixed=dict(fixed or {}),
            prep=prep,
            lunchbox=lunchbox,
            prefer_easy=prefer_easy,
            goal=goal,
            taste=taste,
            start_stock=start_stock,
            solo=solo,
            wide=candidates if scale is not None else None,
            full=full,
        )
        missed = sum(1 for d in week.days if not d.within_tolerance)
        if best is None or missed < best[0]:
            best = (missed, week, pool)
        if missed == 0:
            break
    assert best is not None
    missed, week, pool = best
    if missed:
        return week
    # 판매 단위로 사서 조금만 쓰는 재료는 빼고 한 번 더 짜 봐요. 목표를 다 맞추면 그걸 써요.
    stock_keys = set((start_stock or {}).keys())
    fixed_ids = {i.dish.id for items in (fixed or {}).values() for i in items}
    drop = (
        low_use_keys((i.dish, i.portion) for d in week.days for m in d.meals for i in m.items)
        - stock_keys
    )
    if not drop:
        return week
    trimmed = [d for d in pool if d.id in fixed_ids or not (d.buy_keys & drop)]
    again = plan_days(
        trimmed,
        targets,
        meals_per_day,
        start_date,
        seed,
        days,
        recent_ids,
        fixed=dict(fixed or {}),
        prep=prep,
        lunchbox=lunchbox,
        prefer_easy=prefer_easy,
        goal=goal,
        taste=taste,
        start_stock=start_stock,
        solo=solo,
        swap_from=[d for d in candidates if not (d.buy_keys & drop)],
    )
    if not all(d.within_tolerance for d in again.days):
        return week
    return again if plan_flaws(again) <= plan_flaws(week) + TRIM_FLAWS else week


def plan_flaws(week: WeekPlan) -> float:
    return sum(d.flaws for d in week.days)


def day_rice(meals: Iterable[Iterable[PlanItem]]) -> Dish | None:
    """이날 끼니(고정한 끼니, AI가 고른 끼니)에 이미 있는 기본 밥. 하루 밥을 이걸로 맞춰요."""
    return next((i.dish for items in meals for i in items if PLAIN_RICE_TAG in i.dish.tags), None)


def slot_needs(
    specs: tuple[SlotSpec, ...],
    day_index: int,
    days: int,
    prep: MealPrep | None = None,
    lunchbox: bool = False,
) -> SlotNeeds:
    """이날 끼니마다 붙는 조건: 아침·도시락 점심, 밀프렙 묶음 첫날의 반복 끼니(냉동 추천)."""
    freezer = prep.freezer_slots(day_index, days) if prep else frozenset()
    return {
        i: label_needs(spec.label, lunchbox) | ({NEED_FREEZER} if i in freezer else set())
        for i, spec in enumerate(specs)
    }


def carry_prep(
    fixed: SlotItems, prep: MealPrep | None, day_index: int, days: int, day: PlanDay
) -> None:
    """밀프렙 묶음의 첫날이면, 반복 끼니의 메뉴와 양을 묶음의 다른 날에 고정으로 넣어요.

    반복 끼니는 메뉴를 바꾸지 않는 끼니라 첫날부터 locked로 둬요. 먹은 걸로 고칠 때는
    다른 고정 끼니처럼 양만 바뀔 수 있어요.
    """
    if prep is None:
        return
    followers = prep.followers(day_index, days)
    if not followers:
        return
    for si in prep.slots:
        if si >= len(day.meals) or not day.meals[si].items:
            continue
        meal = day.meals[si]
        meal.state = "locked"
        for d2 in followers:
            if (d2, si) not in fixed:  # 사용자가 이미 고정한 끼니는 그대로 둬요
                fixed[(d2, si)] = [
                    PlanItem(dish=i.dish, portion=i.portion, fixed=True) for i in meal.items
                ]


def solve_day_with_boost(
    picker: RulePicker,
    template: list[PlanMeal],
    items: dict[int, list[PlanItem]],
    choices: list[Choice],
    targets: Targets,
    needs: SlotNeeds | None = None,
    allow_hard: bool = True,
    quick: bool = False,
) -> tuple[PlanDay, float]:
    """하루를 풀고, 허용 오차를 못 맞추면 메뉴 자리나 단백질 보충 자리를 더해 다시 풀어요.

    단백질 보충은 고정한 끼니에는 더하지 않고, 끼니 조건(needs)이 있으면 맞는 메뉴만 더해요.
    고르는 취향(새 주재료 벌점, 한 끼 단백질·아침 열량 상한)을 넣고 다 해 봐도 못 맞추면 취향을
    빼고 한 번 더 해요: 목표가 먼저예요. allow_hard=False면 취향을 뺀 풀이는 하지 않아요 (다른
    후보로 다시 해 볼 기회가 남았을 때: 채소·다양성을 지킨 답을 먼저 찾아요). quick이면 메뉴를
    더하는 단계를 줄여요 (자리마다 바꿀 후보가 이미 많아 한 번 푸는 데 오래 걸릴 때).
    """
    day, objective = _solve_stages(
        picker, template, items, choices, targets, needs, soft=True, quick=quick
    )
    if not day.within_tolerance and allow_hard:
        d2, o2 = _solve_stages(
            picker, template, items, choices, targets, needs, soft=False, quick=quick
        )
        if _score(d2, o2) < _score(day, objective):
            day, objective = d2, o2
    return _add_veg(picker, template, day, objective, targets, needs)


def _add_veg(
    picker: RulePicker,
    template: list[PlanMeal],
    day: PlanDay,
    objective: float,
    targets: Targets,
    needs: SlotNeeds | None,
) -> tuple[PlanDay, float]:
    """채소가 거의 없는 점심·저녁에 채소 반찬을 하나 더해 봐요. 목표를 그대로 맞출 때만 받아요.

    단백질을 맞추느라 반찬 자리를 달걀·두부로 채우면 채소가 없는 끼니가 열에 하나 나왔어요
    (2026-12-25). 메뉴는 그대로 두고 밥 크기만 바꿔요.
    """
    choices = picker.veg_choices(day, needs)
    # 두 끼니를 한 번에 못 더하면 한 끼니씩이라도
    for some in [choices, *([c] for c in choices if len(choices) > 1)]:
        if not some:
            break
        items = {m.slot_index: list(m.items) for m in day.meals if m.items}
        need_all = [replace(c, required=True) for c in some]
        # 목표를 맞춘 날이면 단백질을 못 맞추는 답은 어차피 버려요
        d2, o2 = _solve_one(
            template, items, need_all, targets, soft=False, need_protein=day.within_tolerance
        )
        better = not day.within_tolerance and _score(d2, o2) < _score(day, o2)
        if d2.within_tolerance or better:
            return d2, o2
    return day, objective


def day_score(picker: RulePicker, day: PlanDay, objective: float) -> tuple:
    """작을수록 좋은 하루: 목표가 먼저, 목표를 맞춘 답끼리는 흠이 적고 새로 살 재료가 적은 쪽."""
    day.flaws = day_flaws(picker, day)
    off, short, miss, _ = _score(day, objective)
    new = {
        k
        for m in day.meals
        for i in m.items
        if not i.fixed
        for k in new_shop_keys(i.dish)
        if k not in picker.week_foods
    }
    return (off, short, miss, day.flaws + NEW_KEY_FLAW * len(new), objective)


def _score(day: PlanDay, objective: float) -> tuple[bool, bool, float, float]:
    """작을수록 좋은 하루: 허용 오차 안, 단백질 목표 채움, 목표에서 벗어난 만큼, 벌점 순.

    취향 벌점을 넣은 풀이와 뺀 풀이는 벌점 크기를 바로 견줄 수 없어서, 허용 오차를 못 맞춘
    날끼리는 목표에서 벗어난 만큼을 먼저 봐요.
    """
    short = day.macros.protein < day.targets.protein - 1e-6
    miss = 0.0 if day.within_tolerance else round(target_miss(day.macros, day.targets), 2)
    return (not day.within_tolerance, short, miss, objective)


def _solve_stages(
    picker: RulePicker,
    template: list[PlanMeal],
    items: dict[int, list[PlanItem]],
    choices: list[Choice],
    targets: Targets,
    needs: SlotNeeds | None,
    soft: bool,
    quick: bool = False,
) -> tuple[PlanDay, float]:
    # 단백질을 못 맞추는 후보는 바로 넘어가고, 맞춘 답끼리만 견줘요
    found: list[tuple[PlanDay, float]] = []

    def met(choices: list[Choice]) -> bool:
        day, objective = _solve_one(template, items, choices, targets, soft, need_protein=True)
        if objective < math.inf:
            found.append((day, objective))
        return day.within_tolerance

    fixed_slots = [si for si, its in items.items() if any(i.fixed for i in its)]
    most = choices
    if not met(choices):
        # 메뉴는 1인분으로만 넣으니, 먼저 끼니마다 같은 나라의 반찬·주반찬을 하나 더 고를 수 있게
        # 하고, 그래도 모자랄 때만 단백질 보충 메뉴(삶은 달걀 등)를 더해요 (억지로 채운 티가 나서)
        # 취향을 뺀 두 번째 풀이(soft=False)는 처음부터 아침에도 메뉴를 더할 수 있게 해요
        bf = not soft
        extra = picker.extra_choices(
            template, fixed_slots, needs, with_boost=False, with_breakfast=bf
        )
        done = bool(extra) and met(choices + extra)
        if not done:
            # 단백질 보충만 더한 것부터, 안 되면 둘 다 더한 것
            boost = picker.boost_choices(template, fixed_slots, needs, with_breakfast=bf)
            most = choices + extra + boost
            if boost:
                done = any(
                    met(choices + more)
                    for more in ((extra + boost,) if quick else (boost, extra + boost))
                )
        if not done and not quick:
            # 아침은 가볍게 두지만, 그래야만 목표를 맞추면(단백질 목표가 아주 높을 때 등) 아침에도
            # 메뉴·단백질 보충을 더해요
            wide = picker.extra_choices(
                template, fixed_slots, needs, with_boost=False, with_breakfast=True
            )
            # 단백질 보충 후보도 넓게 (주 후반에는 자주 쓰던 보충 메뉴가 한 주 횟수를 다 써요)
            wide += picker.boost_choices(
                template, fixed_slots, needs, with_breakfast=True, k=CANDIDATES_PER_CHOICE
            )
            most = choices + wide
            met(most)
    if not found:
        # 어떤 후보로도 단백질을 못 맞추면, 후보가 가장 많은 자리에서 단백질을 벌점으로 바꿔 풀어요
        found.append(_solve_one(template, items, most, targets, soft))
    return min(found, key=lambda f: _score(*f))


def _solve_one(
    template: list[PlanMeal],
    items: dict[int, list[PlanItem]],
    choices: list[Choice],
    targets: Targets,
    soft: bool = True,
    need_protein: bool = False,
) -> tuple[PlanDay, float]:
    # 다시 풀 때 앞선 결과가 섞이지 않게 항목을 새로 만들어요 (고정 항목은 양 그대로).
    meals = [
        PlanMeal(
            slot_index=m.slot_index,
            label=m.label,
            kcal_share=m.kcal_share,
            items=[
                PlanItem(dish=i.dish, portion=i.portion if i.fixed else 1.0, fixed=i.fixed)
                for i in items.get(m.slot_index, [])
            ],
            state="locked" if any(i.fixed for i in items.get(m.slot_index, [])) else "planned",
            max_dishes=m.max_dishes,
        )
        for m in template
    ]
    day = PlanDay(meals=meals, targets=targets)
    result = solve_day(day, choices, soft=soft, need_protein=need_protein)
    return day, result.objective
