"""미리 정한 3일 식단: 짜 줄 끼니만 짜고, "먹고 기록" 끼니는 한 끼 몫을 비워 둬요.

2026-12-23 정한 방향이에요.
- 식단은 미리 확정해요. 기록해도 그날 메뉴는 바꾸지 않고, 합계와 간식 권고만 다시 계산해요.
- "먹고 기록" 끼니(기본은 아침)는 자리 표시 항목(`log_item`)으로 채워 두고 엔진이 짜지 않아요.
  자리 표시 영양은 최근 기록 평균으로 배우고(`expected_log_macros`), 기록이 적으면 끼니 비율이에요.
- 자리 표시 단백질은 끼니 비율보다 적게 쳐서(LOG_PROTEIN_RATIO), 짜 주는 끼니가 여유를 둬요.
- 짜 준 끼니를 안 먹으면 내일부터만 다시 짜요 (남은 재료, 상하기 쉬운 재료 먼저: rule_picker).
"""

from collections.abc import Iterable, Mapping
from dataclasses import dataclass

from app.planner.types import Dish, Macros, PlanDay, PlanItem, Targets

# 자리 표시 메뉴 태그와 역할. 장보기·화면·저장에서는 이 항목을 빼요.
LOG_TAG = "기록끼니"
LOG_ROLE = "logged"
# 자리 표시 단백질은 끼니 비율의 이만큼만 쳐요 (나머지는 짜 주는 끼니가 채워서 여유를 둬요)
LOG_PROTEIN_RATIO = 0.6
# 대신 짜 주는 끼니의 단백질이 제 몫(열량 비율)의 이 배수를 넘지 않게 해요. 저녁 하나만 짜는
# 식단에서 하루 단백질의 60% 이상을 저녁이 떠맡아 닭가슴살만 나왔어요 (2027-01-01).
# 덜 먹은 만큼은 protein_advice가 간식으로 권해요.
PLANNED_PROTEIN_MAX = 1.25
# 이만큼 기록이 모이면 평균으로 배워요
MIN_HISTORY = 3
# 배운 열량은 끼니 비율 열량의 이 배수 안으로 묶어요 (기록 실수로 식단이 크게 흔들리지 않게)
LEARN_MAX_RATIO = 1.6
# 이보다 적게 모자라면 권고하지 않아요 (g)
ADVICE_MIN_SHORT_G = 8.0
ADVICE_STEP_G = 5.0


def expected_log_macros(
    targets: Targets,
    kcal_share: float,
    history: Iterable[Macros] = (),
    skips_meal: bool = False,
) -> Macros:
    """ "먹고 기록" 끼니에 비워 둘 영양.

    skips_meal("아침은 거의 안 먹어요")이면 0이에요. 기록(안 먹은 날은 0)이 MIN_HISTORY개 이상이면
    그 평균, 아니면 끼니 비율로 쳐요. 식단을 짤 때는 `planning_logs`로 단백질을 줄여 넣어요.
    """
    if skips_meal:
        return Macros()
    past = list(history)
    base = targets.scaled(kcal_share)
    if len(past) >= MIN_HISTORY:
        total = Macros()
        for m in past:
            total = total + m
        avg = total.scaled(1 / len(past))
        cap = base.kcal * LEARN_MAX_RATIO
        if avg.kcal > cap > 0:
            avg = avg.scaled(cap / avg.kcal)
        base = avg
    return base


def planning_logs(targets: Targets, expected: Mapping[int, Macros]) -> dict[int, Macros]:
    """식단을 짤 때 자리 표시에 넣는 영양: 단백질만 줄여서(LOG_PROTEIN_RATIO) 여유를 둬요.

    먹고 기록하는 끼니가 많을수록 덜 줄여요. 그러지 않으면 짜 주는 끼니가 너무 무거워져요
    (PLANNED_PROTEIN_MAX).
    """
    kcal = sum(m.kcal for m in expected.values())
    protein = sum(m.protein for m in expected.values())
    if protein <= 0 or targets.kcal <= 0:
        return dict(expected)
    planned_share = max(0.0, 1 - kcal / targets.kcal)
    need = targets.protein * (1 - PLANNED_PROTEIN_MAX * planned_share) / protein
    ratio = min(1.0, max(LOG_PROTEIN_RATIO, need))
    return {si: Macros(m.kcal, m.protein * ratio, m.carb, m.fat) for si, m in expected.items()}


def log_dish(slot_index: int, label: str, macros: Macros) -> Dish:
    """자리 표시 메뉴: 영양만 있고 재료·알레르기가 없어요. id는 음수라 카탈로그와 겹치지 않아요."""
    return Dish(
        id=-(slot_index + 1),
        name=f"{label} (먹고 기록)",
        slot_role=LOG_ROLE,
        per_serving=macros,
        portion_min=1.0,
        portion_max=1.0,
        tags=frozenset({LOG_TAG}),
    )


def log_item(slot_index: int, label: str, macros: Macros) -> PlanItem:
    return PlanItem(dish=log_dish(slot_index, label, macros), portion=1.0, fixed=True)


def is_log_item(item: PlanItem) -> bool:
    return LOG_TAG in item.dish.tags


def log_fixed(
    days: int, slots: dict[int, tuple[str, Macros]]
) -> dict[tuple[int, int], list[PlanItem]]:
    """plan_days의 fixed로 넘길 자리 표시. slots: 끼니 번호 → (이름, 영양)."""
    return {
        (d, si): [log_item(si, label, macros)]
        for d in range(days)
        for si, (label, macros) in slots.items()
    }


def strip_log_items(day: PlanDay) -> None:
    """저장하기 전에 자리 표시 항목을 빼요. 끼니는 state="log"로 남겨요."""
    for meal in day.meals:
        if any(is_log_item(i) for i in meal.items):
            meal.items = [i for i in meal.items if not is_log_item(i)]
            meal.state = "log"


@dataclass(frozen=True)
class ProteinAdvice:
    short_g: float
    message: str


def protein_advice(target_protein: float, day_total: Macros) -> ProteinAdvice | None:
    """오늘 합계(먹은 것 + 남은 짜 준 끼니)로 단백질이 모자라면 간식을 권고해요."""
    short = target_protein - day_total.protein
    if short < ADVICE_MIN_SHORT_G:
        return None
    grams = max(ADVICE_STEP_G, round(short / ADVICE_STEP_G) * ADVICE_STEP_G)
    return ProteinAdvice(
        short_g=grams,
        message=f"단백질이 {grams:.0f}g 모자라요. 간식으로 프로틴 음료 등으로 채워 보세요.",
    )
