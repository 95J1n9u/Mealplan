"""영양을 고르게, 메뉴를 다양하게: 채소·나트륨 벌점, 같은 고기 돌리기, 1인 가구 끼니 틀."""

import random

from app.planner.candidates import by_role
from app.planner.combo import clash, day_same_family, day_same_side_protein, protein_family
from app.planner.optimizer import Choice, solve_day, target_miss
from app.planner.rule_picker import VEG_SIDE_G, RulePicker, boost_ok, is_boost, veg_sides
from app.planner.templates import SlotSpec, fits_template
from app.planner.types import (
    NEED_STEW,
    Dish,
    Macros,
    PlanDay,
    PlanItem,
    PlanMeal,
    Targets,
    fits,
    is_stew,
)
from app.planner.week import solve_day_with_boost
from app.vegetables import veg_grams


def dish(i, role, kcal, p, c, f, **kw):
    kw.setdefault("name", f"메뉴{i}")
    return Dish(id=i, slot_role=role, per_serving=Macros(kcal, p, c, f), **kw)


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


def test_solo_meal_can_be_rice_and_a_hearty_stew():
    """1인 가구 점심·저녁에도 "밥 + 든든한 찌개 (+ 반찬)"는 돼요. 맑은 콩나물국은 안 돼요."""
    none = frozenset()
    assert fits_template([("staple", none), ("soup", none), ("side", none)], "meal", solo=True)
    stew = dish(1, "soup", 250, 20, 10, 12, name="순두부찌개", main_foods=("순두부",))
    clear = dish(2, "soup", 40, 3, 4, 1, name="콩나물국", main_foods=("콩나물",))
    need = frozenset({NEED_STEW})
    assert is_stew(stew) and fits(stew, need)
    assert not is_stew(clear) and not fits(clear, need)
    # 찌개도 끼니의 중심이라 같은 날 두부 주반찬과는 겹친다고 봐요
    tofu_main = dish(3, "main", 250, 18, 8, 14, name="두부조림", main_foods=("두부",))
    assert day_same_family(stew, tofu_main) and not day_same_family(clear, tofu_main)


def test_solo_picker_proposes_stew_meals_without_a_main():
    """찌개 틀을 고른 끼니의 국 자리는 든든한 찌개뿐이고, 더하는 자리에도 주반찬이 없어요."""
    rice = dish(1, "staple", 300, 6, 65, 1, tags=frozenset({"기본밥"}))
    stews = [dish(10 + i, "soup", 250, 20, 10, 12, main_foods=(f"찌개{i}",)) for i in range(4)]
    clear = [dish(20 + i, "soup", 40, 3, 4, 1, main_foods=(f"맑은국{i}",)) for i in range(4)]
    sides = [dish(30 + i, "side", 60, 3, 6, 2, main_foods=(f"나물{i}",)) for i in range(4)]
    mains = [dish(40 + i, "main", 250, 25, 5, 12, main_foods=(f"고기{i}",)) for i in range(4)]
    dishes = by_role([rice, *stews, *clear, *sides, *mains])
    spec = SlotSpec("저녁", "meal", 1.0)
    seen = 0
    for seed in range(30):
        picker = RulePicker(dishes, random.Random(seed), solo=True, days=3)
        picker.start_day()
        choices = picker.propose_meal(spec, 0)
        soups = [d for c in choices for d in c.candidates if d.slot_role == "soup"]
        if not soups:
            continue
        seen += 1
        assert all(is_stew(d) for d in soups)
        more = picker.extra_choices([PlanMeal(0, "저녁", 1.0)])
        assert not any(d.slot_role == "main" for c in [*choices, *more] for d in c.candidates)
    assert 3 <= seen <= 20


def test_tofu_twice_a_day_is_avoided_even_as_side_dishes():
    boost = frozenset({"protein_boost"})
    a = dish(1, "side", 90, 7, 4, 5, name="두부조림", main_foods=("두부",))
    b = dish(2, "side", 170, 13, 3, 11, name="두부 구이", main_foods=("두부",), tags=boost)
    egg = dish(3, "side", 90, 7, 1, 6, name="달걀프라이", main_foods=("달걀",))
    assert day_same_side_protein(a, b)
    assert not day_same_side_protein(a, egg) and not day_same_side_protein(a, a)


def test_dried_pollack_names_are_the_same_food():
    soup = dish(1, "soup", 128, 15, 5, 5, name="북엇국", main_foods=("북어",))
    side = dish(2, "side", 90, 10, 6, 3, name="황태채볶음", main_foods=("황태",))
    assert clash(soup, side) == "same_food"


def test_target_miss_is_zero_inside_tolerance():
    t = Targets(2000, 120, 230, 60)
    assert target_miss(Macros(2050, 120, 230, 60), t) == 0
    assert target_miss(Macros(2300, 120, 230, 60), t) > 0


def test_snack_never_gets_rice_side_dishes():
    """멸치볶음·계란 장조림·두부 구이는 밥반찬이라 간식 끼니에 안 놓아요."""
    tofu = dish(1, "side", 120, 11, 3, 7, tags=frozenset({"protein_boost"}))
    yogurt = dish(2, "snack", 120, 12, 8, 3, tags=frozenset({"protein_boost"}))
    assert not boost_ok(tofu, "간식", "muscle") and boost_ok(tofu, "저녁", "muscle")
    assert boost_ok(yogurt, "간식", "muscle")
    picker = RulePicker(by_role([tofu, yogurt]), random.Random(1), goal="muscle")
    assert [d.id for d in picker.sample_boost(snack=True)] == [2]


def _veg_picker(dishes):
    picker = RulePicker(by_role(dishes), random.Random(1))
    picker.start_day()
    return picker


def test_low_veg_meal_gets_one_more_vegetable_side():
    main = dish(1, "main", 300, 30, 40, 9, main_foods=("닭고기",))
    egg = dish(2, "side", 120, 11, 3, 5, main_foods=("달걀",))
    greens = dish(3, "side", 40, 2, 5, 1, veg_g=80, main_foods=("시금치",))
    day = PlanDay(
        meals=[PlanMeal(0, "점심", 1.0, items=[PlanItem(main, 1.0), PlanItem(egg, 1.0)])],
        targets=Targets(450, 40, 45, 15),
    )
    picker = _veg_picker([main, egg, greens])
    assert [c.meal_index for c in picker.veg_choices(day)] == [0]
    # 이미 채소가 있거나, 사용자가 고정한 끼니, 간식은 그대로 둬요
    day.meals[0].items.append(PlanItem(greens, 1.0))
    assert picker.veg_choices(day) == []
    day.meals[0].items = [PlanItem(main, 1.0, fixed=True)]
    assert picker.veg_choices(day) == []
    day.meals[0] = PlanMeal(0, "오후 간식", 1.0, items=[PlanItem(egg, 1.0)])
    assert picker.veg_choices(day) == []


def test_vegetable_side_is_added_only_when_targets_still_fit():
    main = dish(1, "main", 300, 30, 40, 9, main_foods=("닭고기",))
    egg = dish(2, "side", 120, 11, 3, 5, main_foods=("달걀",))
    greens = dish(3, "side", 40, 2, 5, 1, veg_g=80, main_foods=("시금치",))

    def solve(targets):
        picker = _veg_picker([main, egg, greens])
        template = [PlanMeal(0, "점심", 1.0)]
        choices = [Choice(0, [main]), Choice(0, [egg])]
        day, _ = solve_day_with_boost(picker, template, {}, choices, targets)
        return day.within_tolerance, {i.dish.id for i in day.meals[0].items}

    assert solve(Targets(450, 40, 45, 15)) == (True, {1, 2, 3})
    # 칼로리가 꽉 차서 더하면 벗어나는 날은 그대로예요
    ok, ids = solve(Targets(410, 40, 43, 14))
    assert ok and ids == {1, 2}


def test_vegetable_side_outside_basket_is_used_when_basket_has_none():
    egg = dish(1, "side", 80, 6, 5, 4)
    greens = dish(2, "side", 60, 2, 8, 2, veg_g=VEG_SIDE_G)
    picker = _veg_picker([egg])
    assert 2 not in {d.id for d in picker.sample_role("side", frozenset(), None)}
    picker.veg_pool = veg_sides([egg, greens])
    assert 2 in {d.id for d in picker.sample_role("side", frozenset(), None)}
