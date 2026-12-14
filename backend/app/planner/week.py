"""AI 없이 규칙 선택기 + 최적화로 여러 날 식단을 만들어요 (generator = rules).

하루마다 선택기가 끼니 자리별 후보를 내고, 최적화가 메뉴와 양을 같이 골라요.
허용 오차를 못 맞추면 단백질 보충 자리를 더해 다시 풀고, 그래도 안 되면 후보를 새로 뽑아
몇 번 더 해 본 뒤 가장 가까운 날을 써요.
"""

import random
from dataclasses import dataclass
from datetime import date, timedelta

from app.planner.candidates import by_role
from app.planner.optimizer import Choice, solve_day
from app.planner.rule_picker import RulePicker
from app.planner.templates import day_template
from app.planner.types import Dish, PlanDay, PlanMeal, Targets

DAY_ATTEMPTS = 3


@dataclass
class WeekPlan:
    start_date: date
    days: list[PlanDay]
    generator: str = "rules"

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
) -> WeekPlan:
    specs = day_template(meals_per_day)
    picker = RulePicker(by_role(candidates), random.Random(seed), recent_ids)
    out: list[PlanDay] = []
    for _ in range(days):
        best: tuple[tuple[int, float], PlanDay] | None = None
        for _attempt in range(attempts):
            meals, choices = picker.propose_day(specs)
            day, objective = _solve(meals, choices, targets)
            if not day.within_tolerance:
                boost = picker.boost_choices(meals)
                if boost:
                    day, objective = _solve(meals, choices + boost, targets)
            score = (0 if day.within_tolerance else 1, objective)
            if best is None or score < best[0]:
                best = (score, day)
            if day.within_tolerance:
                break
        assert best is not None
        picker.commit_day(best[1].meals)
        out.append(best[1])
    return WeekPlan(start_date=start_date, days=out)


def _solve(
    template: list[PlanMeal], choices: list[Choice], targets: Targets
) -> tuple[PlanDay, float]:
    meals = [
        PlanMeal(slot_index=m.slot_index, label=m.label, kcal_share=m.kcal_share) for m in template
    ]
    day = PlanDay(meals=meals, targets=targets)
    result = solve_day(day, choices)
    return day, result.objective
