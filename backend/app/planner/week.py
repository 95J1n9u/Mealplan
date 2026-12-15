"""AI 없이 규칙 선택기 + 최적화로 여러 날 식단을 만들어요 (generator = rules).

하루마다 선택기가 끼니 자리별 후보를 내고, 최적화가 메뉴와 양을 같이 골라요.
허용 오차를 못 맞추면 단백질 보충 자리를 더해 다시 풀고, 그래도 안 되면 후보를 새로 뽑아
몇 번 더 해 본 뒤 가장 가까운 날을 써요.

AI가 고른 식단(planner/ai_week.py)도 하루 풀기는 여기 `solve_day_with_boost`를 같이 써요.
"""

import random
from dataclasses import dataclass, field
from datetime import date, timedelta

from app.planner.candidates import by_role
from app.planner.optimizer import Choice, solve_day
from app.planner.rule_picker import RulePicker
from app.planner.templates import day_template
from app.planner.types import Dish, MealPrep, PlanDay, PlanItem, PlanMeal, Targets

DAY_ATTEMPTS = 3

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
) -> WeekPlan:
    """fixed에 있는 끼니(고정한 끼니)는 그대로 두고 나머지만 채워요.

    prep(밀프렙)이 있으면 묶음 첫날의 반복 끼니를 냉동 추천 메뉴로 채우고,
    묶음의 다른 날에 고정 끼니로 넣어요.
    """
    fixed = dict(fixed or {})
    specs = day_template(meals_per_day)
    picker = RulePicker(by_role(candidates), random.Random(seed), recent_ids)
    out: list[PlanDay] = []
    for d in range(days):
        day_fixed = {s: items for (di, s), items in fixed.items() if di == d}
        freezer = prep.freezer_slots(d, days) if prep else frozenset()
        best: tuple[tuple[int, float], PlanDay] | None = None
        for _attempt in range(attempts):
            meals, choices = picker.propose_day(specs, freezer)
            choices = [c for c in choices if c.meal_index not in day_fixed]
            day, objective = solve_day_with_boost(
                picker, meals, day_fixed, choices, targets, freezer
            )
            score = (0 if day.within_tolerance else 1, objective)
            if best is None or score < best[0]:
                best = (score, day)
            if day.within_tolerance:
                break
        assert best is not None
        picker.commit_day(best[1].meals)
        carry_prep(fixed, prep, d, days, best[1])
        out.append(best[1])
    return WeekPlan(start_date=start_date, days=out)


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
    freezer_slots: frozenset[int] = frozenset(),
) -> tuple[PlanDay, float]:
    """하루를 풀고, 허용 오차를 못 맞추면 단백질 보충 자리를 더해 한 번 더 풀어요.

    단백질 보충은 고정한 끼니에는 더하지 않고, freezer_slots(밀프렙 반복 끼니)에는
    냉동 추천 메뉴만 더해요.
    """
    day, objective = _solve(template, items, choices, targets)
    if not day.within_tolerance:
        fixed_slots = [si for si, its in items.items() if any(i.fixed for i in its)]
        boost = picker.boost_choices(template, fixed_slots, freezer_slots)
        if boost:
            day, objective = _solve(template, items, choices + boost, targets)
    return day, objective


def _solve(
    template: list[PlanMeal],
    items: dict[int, list[PlanItem]],
    choices: list[Choice],
    targets: Targets,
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
        )
        for m in template
    ]
    day = PlanDay(meals=meals, targets=targets)
    result = solve_day(day, choices)
    return day, result.objective
