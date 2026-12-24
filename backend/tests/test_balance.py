"""영양을 고르게, 메뉴를 다양하게: 채소·나트륨 벌점, 같은 고기 돌리기, 1인 가구 끼니 틀."""

import random

from app.planner.candidates import by_role
from app.planner.combo import protein_family
from app.planner.optimizer import Choice, solve_day, target_miss
from app.planner.rule_picker import VEG_SIDE_G, RulePicker, is_boost
from app.planner.templates import fits_template
from app.planner.types import Dish, Macros, PlanDay, PlanMeal, Targets
from app.vegetables import veg_grams


def dish(i, role, kcal, p, c, f, **kw):
    return Dish(id=i, name=f"메뉴{i}", slot_role=role, per_serving=Macros(kcal, p, c, f), **kw)


def lunch(choices, targets=None):
    targets = targets or Targets(500, 20, 60, 15)
    day = PlanDay(meals=[PlanMeal(0, "점심", 1.0)], targets=targets)
    solve_day(day, choices)
    return [i.dish.id for i in day.meals[0].items]


def test_veg_grams_counts_only_vegetables():
    got = veg_grams(
        [
            ("시금치_생것", "veg", 70),
            ("마늘_구근_생것", "veg", 5),
            ("감자_수미_생것", "veg", 100),
            ("사과_부사_생것", "veg", 100),
            ("돼지고기_안심_생것", "meat", 100),
            ("미역_말린것", "seafood", 5),
        ]
    )
    assert got == 70 + 5 * 8


def test_optimizer_prefers_vegetable_side():
    main = dish(1, "main", 400, 25, 50, 12)
    egg = dish(2, "side", 80, 3, 8, 3)
    greens = dish(3, "side", 80, 3, 8, 3, veg_g=80)
    assert lunch([Choice(0, [main]), Choice(0, [egg, greens])]) == [1, 3]


def test_optimizer_prefers_less_salty_menu():
    salty = dish(1, "main", 480, 25, 58, 14, sodium_mg=4500)
    mild = dish(2, "main", 480, 25, 58, 14, sodium_mg=600)
    assert lunch([Choice(0, [salty, mild])]) == [2]


def test_kept_menu_stays_when_both_fit():
    ai = dish(1, "main", 480, 25, 58, 14)
    other = dish(2, "main", 500, 25, 60, 15)
    assert lunch([Choice(0, [ai, other], keep=1)]) == [1]


def test_side_candidates_include_vegetables():
    eggs = [dish(i, "side", 80, 6, 5, 4) for i in range(1, 41)]
    greens = [dish(i, "side", 60, 2, 8, 2, veg_g=VEG_SIDE_G) for i in range(41, 43)]
    picker = RulePicker(by_role([*eggs, *greens]), random.Random(1))
    cands = picker.sample_role("side", frozenset(), None)
    assert {41, 42} <= {d.id for d in cands}


def test_recent_meat_costs_more():
    pork = [dish(i, "main", 300, 25, 5, 15, main_foods=("돼지고기 (안심)",)) for i in range(1, 5)]
    fish = dish(9, "main", 300, 25, 5, 15, main_foods=("고등어",))
    picker = RulePicker({}, random.Random(1), recent_ids={1, 2, 3}, recent_pool=[*pork, fish])
    assert picker.feature_cost(pork[3]) > picker.feature_cost(fish)


def test_boost_includes_tofu_side_and_eggs_are_limited():
    tofu = dish(1, "side", 120, 11, 3, 7, main_foods=("두부",))
    egg = dish(2, "side", 120, 11, 3, 7, main_foods=("달걀",))
    assert is_boost(tofu) and is_boost(egg)
    picker = RulePicker({}, random.Random(1), days=3)
    assert picker.egg_ok(egg)
    picker.commit_dishes([egg])
    assert not picker.egg_ok(egg) and picker.egg_ok(tofu)
    picker.spread_families = False  # 목표를 못 맞춰 다시 짤 때는 풀어요
    assert picker.egg_ok(egg)


def test_protein_family_knows_more_fish():
    assert protein_family(dish(1, "main", 1, 1, 1, 1, main_foods=("임연수어",))) == "fish"
    assert protein_family(dish(1, "one_dish", 1, 1, 1, 1, main_foods=("다랑어",))) == "fish"


def test_solo_template_has_no_lunch_soup():
    none = frozenset()
    solo = [("staple", none), ("main", none), ("side", none)]
    assert fits_template(solo, "meal", solo=True)
    assert not fits_template([*solo, ("soup", none)], "meal", solo=True)


def test_target_miss_is_zero_inside_tolerance():
    t = Targets(2000, 120, 230, 60)
    assert target_miss(Macros(2050, 120, 230, 60), t) == 0
    assert target_miss(Macros(2300, 120, 230, 60), t) > 0
