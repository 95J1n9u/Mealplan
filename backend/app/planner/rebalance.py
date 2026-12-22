"""먹은 걸로 수정한 뒤 남은 끼니 양을 다시 맞춰요 (AI는 부르지 않아요).

- eaten(먹은 걸로 고친 끼니)의 항목은 양을 바꾸지 않아요.
- locked(고정한 끼니)는 메뉴는 그대로 두고 양만 바꿀 수 있어요.
- skipped(건너뛴 끼니)는 0으로 쳐요.
- planned, locked 끼니의 양을 다시 풀어요.
- 남은 끼니로 못 맞추고 단백질이 모자라면, 모자란 만큼(최대 30g)을 다음 날 단백질 목표에 더해요.
  칼로리를 넘겼어도 다음 날 칼로리는 깎지 않아요.
"""

from dataclasses import dataclass

from app.planner.optimizer import solve_day, within_tolerance
from app.planner.types import PlanDay, PlanItem, PlanMeal, Targets

MAX_PROTEIN_CARRY_G = 30.0


@dataclass
class RebalanceResult:
    within_tolerance: bool
    # 다음 날 단백질 목표에 더할 양 (g)
    carry_protein_g: float


def rebalance_day(day: PlanDay) -> RebalanceResult:
    """day의 planned 항목 양을 바꿔요. 다른 상태의 끼니는 그대로 둬요."""
    work_meals: list[PlanMeal] = []
    free_pairs: list[tuple[PlanItem, PlanItem]] = []
    for meal in day.meals:
        work = PlanMeal(
            slot_index=meal.slot_index,
            label=meal.label,
            kcal_share=meal.kcal_share,
            state=meal.state,
        )
        if meal.state != "skipped":
            for item in meal.items:
                fixed = item.fixed or meal.state == "eaten"
                copy = PlanItem(dish=item.dish, portion=item.portion, fixed=fixed)
                work.items.append(copy)
                if not fixed:
                    free_pairs.append((item, copy))
        work_meals.append(work)

    work_day = PlanDay(meals=work_meals, targets=day.targets)
    if free_pairs:
        solve_day(work_day, soft=False)  # 먹은 뒤 다시 맞출 때는 목표만 봐요
        for original, copy in free_pairs:
            original.portion = copy.portion
    totals = work_day.macros
    ok = within_tolerance(totals, day.targets)
    day.within_tolerance = ok
    short = day.targets.protein - totals.protein
    carry = min(MAX_PROTEIN_CARRY_G, short) if (not ok and short > 0) else 0.0
    return RebalanceResult(within_tolerance=ok, carry_protein_g=round(carry, 1))


def next_day_targets(targets: Targets, carry_protein_g: float) -> Targets:
    """다음 날 목표: 단백질만 더하고 칼로리는 그대로예요."""
    return Targets(
        kcal=targets.kcal,
        protein=targets.protein + carry_protein_g,
        carb=targets.carb,
        fat=targets.fat,
    )
