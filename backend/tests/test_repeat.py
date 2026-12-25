"""같은 재료가 자꾸 나오지 않게: 장바구니의 채소 가짓수, AI 답 검사, 규칙 선택기, 최적화."""

import random
from datetime import date

from app.planner.basket import Need, pick_basket
from app.planner.candidates import by_role
from app.planner.combo import food_uses_free
from app.planner.llm_prompt import DayPick, MealPick, WeekPick
from app.planner.optimizer import Choice, solve_day
from app.planner.rule_picker import RulePicker
from app.planner.templates import PLAIN_RICE_TAG, day_template
from app.planner.types import Dish, Macros, PlanDay, PlanMeal, Targets
from app.planner.validator import validate_week


def dish(i, name, role, foods, kcal=200, veg=0.0, p=5) -> Dish:
    keys = frozenset(foods)
    return Dish(
        id=i, name=name, slot_role=role, per_serving=Macros(kcal, p, 10, 5),
        main_foods=tuple(foods), buy_keys=keys, veg_g=veg,
    )  # fmt: skip


RICE = Dish(1, "흰쌀밥", "staple", Macros(300, 6, 66, 1), tags=frozenset({PLAIN_RICE_TAG}))
MAINS = [
    dish(10, "고등어조림", "main", ["고등어"], p=30),
    dish(11, "고등어 된장조림", "main", ["고등어"], p=30),
    dish(12, "돼지 안심 구이", "main", ["돼지고기"], p=30),
    dish(13, "닭가슴살 볶음", "main", ["닭고기"], p=30),
    dish(14, "소고기 볶음", "main", ["소고기"], p=30),
    dish(15, "연어 구이", "main", ["연어"], p=30),
    dish(16, "오징어볶음", "main", ["오징어"], p=30),
    dish(17, "두부조림", "main", ["두부"], p=20),
]
GAJI = [
    dish(20 + i, name, "side", ["가지"], 60, veg=100)
    for i, name in enumerate(["가지나물", "가지볶음", "가지조림", "가지찜", "가지구이", "가지전"])
]
VEGS = [
    dish(30, "시금치나물", "side", ["시금치"], 60, veg=100),
    dish(31, "콩나물무침", "side", ["콩나물"], 60, veg=100),
    dish(32, "무나물", "side", ["무"], 60, veg=100),
    dish(33, "오이무침", "side", ["오이"], 60, veg=100),
]
ALL = [RICE, *MAINS, *GAJI, *VEGS]
DATES = [date(2027, 1, 4), date(2027, 1, 5), date(2027, 1, 6)]


def test_basket_needs_several_vegetables():
    need = Need("side", 5, min_veg_g=50, per_food=2)
    n, foods = need.count_of(GAJI)
    assert n == 2 and foods == {"가지": 2}
    picker = RulePicker(by_role(ALL), random.Random(1))
    _, dishes = pick_basket([*GAJI, *VEGS], picker, [need], random.Random(1))
    assert len({d.main_foods[0] for d in dishes}) >= 3


def _validate(meals: dict[tuple[int, int], list[int]], allowed=ALL):
    pick = WeekPick(
        core_foods=[],
        days=[
            DayPick(
                date=d.isoformat(),
                meals=[MealPick(slot_index=s, dish_ids=meals[(i, s)]) for s in (0, 1)],
            )
            for i, d in enumerate(DATES)
        ],
    )
    return validate_week(
        pick, dates=DATES, slots=day_template(2), allowed={d.id: d for d in allowed}, solo=True
    )


def _screenshot() -> dict[tuple[int, int], list[int]]:
    """2026-12-25 사용자 화면: 여섯 끼 중 다섯 끼에 가지, 하루 두 끼 고등어조림."""
    return {
        (0, 0): [1, 14, 22], (0, 1): [1, 12, 20],
        (1, 0): [1, 10, 21], (1, 1): [1, 11, 24],
        (2, 0): [1, 13, 23], (2, 1): [1, 16, 32],
    }  # fmt: skip


def test_validator_repairs_repeated_food_and_same_day_main():
    out = _validate(_screenshot())
    assert not out.failed
    sides = [d for ds in out.accepted.values() for d in ds if d.main_foods == ("가지",)]
    assert len(sides) <= food_uses_free(3) == 2
    day2 = [d.main_foods[0] for s in (0, 1) for d in out.accepted[(1, s)] if d.slot_role == "main"]
    assert day2[0] == "고등어" and day2[1] != "고등어"
    # 채소 반찬 자리에는 채소 반찬으로 바꿔요
    assert all(any(d.veg_g for d in ds) for ds in out.accepted.values())


def test_validator_keeps_repeat_when_nothing_else():
    out = _validate(_screenshot(), allowed=[RICE, *MAINS, *GAJI, VEGS[2]])
    assert not out.failed  # 다른 채소 반찬이 없으면 겹친 채로 둬요
    assert any(i.reason == "repeat_kept" for i in out.issues) or all(
        len(ds) >= 2 for ds in out.accepted.values()
    )


def test_picker_stops_overused_vegetable_and_forgets():
    picker = RulePicker(by_role(ALL), random.Random(1), days=3)
    for d in GAJI[:2]:
        picker.commit_dishes([d], day=0)
    assert picker.food_over(GAJI[2]) == 1 and not picker.food_ok(GAJI[2])
    assert picker.feature_cost(GAJI[2]) > picker.feature_cost(VEGS[0])
    assert all(d.main_foods != ("가지",) for d in picker.sample("side", k=4))
    picker.spread_families = False  # 다시 시도할 때도 채소는 제한해요
    assert not picker.food_ok(GAJI[2])
    picker.forget_dish(GAJI[1], 0)
    assert picker.food_ok(GAJI[2]) and picker.week_counts[GAJI[1].id] == 0


def test_optimizer_spreads_same_food_over_days():
    meals = [PlanMeal(0, "점심", 0.5), PlanMeal(1, "저녁", 0.5)]
    day = PlanDay(meals=meals, targets=Targets(120, 10, 20, 10))
    solve_day(day, [Choice(0, [GAJI[0]]), Choice(1, [GAJI[1], VEGS[0]])])
    assert [i.dish.id for i in day.meals[1].items] == [VEGS[0].id]
