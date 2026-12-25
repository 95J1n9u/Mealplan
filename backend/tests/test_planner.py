"""식단 엔진 (DB 없이)."""

import random
from collections import Counter
from dataclasses import replace
from datetime import date, timedelta

import pytest

from app.cook_effort import EASY, HARD, NORMAL, cook_effort
from app.familiar import is_unusual
from app.meal_fit import breakfast_ok, lunchbox_ok
from app.planner.candidates import by_role, filter_candidates
from app.planner.combo import feature_foods
from app.planner.optimizer import Choice, solve_day, within_tolerance
from app.planner.rebalance import next_day_targets, rebalance_day
from app.planner.rule_picker import (
    MAX_PER_WEEK,
    RulePicker,
    is_boost,
    seed_for,
    under_week_limit,
)
from app.planner.shopping import (
    BuyUnit,
    FoodInfo,
    build_shopping_list,
    buy_label_of,
    buy_text,
    choose_purchase,
    merge_needs,
    needs_for,
    piece_of,
    piece_texts,
    smallest_piece_g,
)
from app.planner.templates import (
    MAX_ITEMS_PER_MEAL,
    PLAIN_RICE_TAG,
    PROTEIN_BOOST_TAG,
    day_template,
    fits_template,
    label_needs,
    rice_portion_choices,
)
from app.planner.types import (
    BuyAmount,
    Dish,
    Macros,
    MealPrep,
    PlanDay,
    PlanItem,
    PlanMeal,
    Targets,
)
from app.planner.week import plan_days


def dish(i, role, kcal, p, c, f, **kw):
    return Dish(id=i, name=f"메뉴{i}", slot_role=role, per_serving=Macros(kcal, p, c, f), **kw)


# 1인분: 밥 300kcal, 고기 반찬 250kcal, 나물 80kcal, 국 100kcal, 간식 200kcal 등
CATALOG = [
    dish(1, "staple", 300, 6, 66, 1, portion_min=0.5, portion_max=1.5),
    dish(2, "staple", 330, 8, 70, 2, portion_min=0.5, portion_max=1.5),
    dish(10, "main", 250, 28, 5, 13, food_ids=frozenset({100})),
    dish(11, "main", 220, 30, 4, 9, food_ids=frozenset({101}), allergens=frozenset({"egg"})),
    dish(12, "main", 300, 22, 10, 19, food_ids=frozenset({102})),
    dish(20, "side", 80, 3, 8, 4),
    dish(21, "side", 60, 2, 9, 2),
    dish(22, "side", 120, 9, 6, 7, food_ids=frozenset({100})),
    dish(30, "soup", 100, 8, 6, 5),
    dish(31, "soup", 90, 6, 9, 3),
    dish(40, "one_dish", 550, 25, 75, 15),
    dish(41, "one_dish", 600, 30, 70, 20),
    dish(50, "snack", 200, 5, 30, 7),
    dish(51, "snack", 150, 20, 3, 6, tags=frozenset({"protein_boost"}), portion_max=2.0),
]


def test_within_tolerance_bounds():
    t = Targets(2000, 120, 230, 60)
    assert within_tolerance(Macros(2100, 120, 240, 50), t)
    assert not within_tolerance(Macros(2101, 120, 230, 60), t)  # 칼로리 +5% 초과
    assert not within_tolerance(Macros(2000, 119.9, 230, 60), t)  # 단백질 부족
    assert not within_tolerance(Macros(2000, 130, 230, 71), t)  # 지방 +11g


def test_solve_day_portions_only_hits_target():
    meals = [
        PlanMeal(
            0, "점심", 0.5, [PlanItem(CATALOG[0]), PlanItem(CATALOG[2]), PlanItem(CATALOG[5])]
        ),
        PlanMeal(
            1, "저녁", 0.5, [PlanItem(CATALOG[1]), PlanItem(CATALOG[4]), PlanItem(CATALOG[8])]
        ),
    ]
    target = Targets(1300, 60, 160, 40)
    day = PlanDay(meals=meals, targets=target)
    solve_day(day)
    for meal in day.meals:
        for item in meal.items:
            assert item.dish.portion_min <= item.portion <= item.dish.portion_max
            assert round(item.portion * 10) == pytest.approx(item.portion * 10)
    assert day.macros.protein >= target.protein - 1e-6
    assert abs(day.macros.kcal - target.kcal) <= 0.05 * target.kcal


def test_plain_rice_only_in_bowl_sizes():
    """기본 밥은 즉석밥 한 개(210g)나 두 개로만 먹어요 (기존 항목과 고를 자리 모두)."""
    choices_ = rice_portion_choices(frozenset({PLAIN_RICE_TAG}), 210.0)
    rice = dish(
        3,
        "staple",
        315,
        6,
        69,
        1,
        serving_g=210.0,
        portion_choices=choices_,
        tags=frozenset({PLAIN_RICE_TAG}),
        portion_min=0.5,
        portion_max=2.0,
    )
    rice2 = replace(rice, id=4)
    meals = [
        PlanMeal(0, "점심", 0.5, [PlanItem(rice), PlanItem(CATALOG[2])]),
        PlanMeal(1, "저녁", 0.5, [PlanItem(CATALOG[4])]),
    ]
    day = PlanDay(meals=meals, targets=Targets(1250, 60, 150, 40))
    result = solve_day(day, [Choice(1, [rice2])])
    assert result.solved
    grams = sorted(
        round(i.portion * 210) for m in day.meals for i in m.items if i.dish.portion_choices
    )
    assert len(grams) == 2 and set(grams) <= {130, 210, 300}


@pytest.fixture
def flexible_portions(monkeypatch):
    """양을 0.1인분 단위로 바꿀 수 있던 예전 방식 (지금은 메뉴를 1인분으로만 넣어요).

    양 맞추기 식 자체를 시험하는 테스트에서만 써요. 기본 밥은 두 개(420g)까지.
    """
    from app.planner import optimizer, templates

    monkeypatch.setattr(optimizer, "WHOLE_PORTIONS", False)
    monkeypatch.setattr(templates, "RICE_BOWL_G", (210.0, 300.0, 420.0))
    monkeypatch.setattr(optimizer, "RICE_BOWL_PENALTY", (0.0, 0.15, 1.0))


def test_two_meals_prefer_one_rice_bowl(flexible_portions):
    """하루 두 끼라 한 끼 양이 많아도 즉석밥 두 개 대신 큰 공기(300g)나 반찬 양으로 맞춰요."""
    rice = dish(
        3,
        "staple",
        315,
        6,
        69,
        1,
        serving_g=210.0,
        portion_choices=rice_portion_choices(frozenset({PLAIN_RICE_TAG}), 210.0),
        tags=frozenset({PLAIN_RICE_TAG}),
        portion_min=0.5,
        portion_max=2.0,
    )
    main = replace(CATALOG[2], portion_max=2.0)
    side = replace(CATALOG[5], portion_max=2.0)
    meals = [
        PlanMeal(0, "점심", 0.5, [PlanItem(rice), PlanItem(main), PlanItem(side)]),
        PlanMeal(1, "저녁", 0.5, [PlanItem(rice), PlanItem(replace(main, id=13)), PlanItem(side)]),
    ]
    # 탄수화물이 많은 목표: 예전엔 한 끼에 즉석밥 두 개(420g)였어요
    day = PlanDay(meals=meals, targets=Targets(1800, 90, 230, 50))
    assert solve_day(day).solved
    grams = [round(i.portion * 210) for m in day.meals for i in m.items if i.dish.portion_choices]
    assert 420 not in grams and set(grams) <= {210, 300}
    assert day.within_tolerance


def test_fixed_items_keep_their_portion():
    fixed = PlanItem(CATALOG[11], portion=1.3, fixed=True)
    meals = [PlanMeal(0, "점심", 0.5, [fixed]), PlanMeal(1, "저녁", 0.5, [PlanItem(CATALOG[2])])]
    solve_day(PlanDay(meals=meals, targets=Targets(1100, 40, 110, 40)))
    assert fixed.portion == 1.3


def test_choices_pick_one_per_required_slot_and_no_duplicates():
    meals = [PlanMeal(0, "점심", 0.5), PlanMeal(1, "저녁", 0.5)]
    mains = [d for d in CATALOG if d.slot_role == "main"]
    choices = [
        Choice(0, [CATALOG[0], CATALOG[1]]),
        Choice(0, mains),
        Choice(1, [CATALOG[0], CATALOG[1]]),
        Choice(1, mains),
        Choice(1, [d for d in CATALOG if d.slot_role == "soup"], required=False),
    ]
    day = PlanDay(meals=meals, targets=Targets(1400, 70, 160, 40))
    result = solve_day(day, choices)
    assert result.solved
    ids = [item.dish.id for m in day.meals for item in m.items]
    assert len(ids) == len(set(ids))
    for m in day.meals:
        roles = [item.dish.slot_role for item in m.items]
        assert roles.count("staple") == 1 and roles.count("main") == 1
        assert len(m.items) <= MAX_ITEMS_PER_MEAL


def test_only_one_liquid_dish_per_meal():
    # 죽(밥 자리 국물 요리)을 고르면 국은 같이 넣지 않아요.
    porridge = dish(3, "staple", 320, 12, 60, 4, liquid=True, serving_g=500)
    soup = dish(32, "soup", 150, 12, 6, 8, liquid=True, serving_g=350)
    meals = [PlanMeal(0, "점심", 1.0)]
    choices = [
        Choice(0, [porridge]),
        Choice(0, [CATALOG[2]]),
        Choice(0, [soup], required=False),
    ]
    day = PlanDay(meals=meals, targets=Targets(720, 52, 71, 25))
    assert solve_day(day, choices).solved
    assert sum(i.dish.liquid for i in day.meals[0].items) == 1


def test_heavy_meal_gets_lighter_portions(flexible_portions):
    # 무게 상한을 넘지 않는 쪽(가벼운 반찬)을 골라요. 영양은 같아요.
    heavy = dish(60, "side", 100, 5, 10, 4, serving_g=900)
    light = dish(61, "side", 100, 5, 10, 4, serving_g=100)
    meals = [PlanMeal(0, "점심", 1.0, [PlanItem(CATALOG[0]), PlanItem(CATALOG[2])])]
    day = PlanDay(meals=meals, targets=Targets(650, 35, 81, 18))
    solve_day(day, [Choice(0, [heavy, light])])
    assert [i.dish.id for i in day.meals[0].items][-1] == 61


def test_protein_soft_when_impossible():
    # 단백질 목표를 절대 못 맞추는 메뉴만 있으면 그래도 가장 가까운 식단을 내요.
    meals = [PlanMeal(0, "점심", 1.0, [PlanItem(CATALOG[5])])]
    day = PlanDay(meals=meals, targets=Targets(100, 50, 10, 5))
    result = solve_day(day)
    assert result.solved and not result.protein_hard
    assert not day.within_tolerance


def test_filter_candidates_allergen_dislike_cuisine():
    cands = filter_candidates(CATALOG, allergens=["egg"], dislike_food_ids=[102])
    ids = {d.id for d in cands}
    assert 11 not in ids and 12 not in ids and 10 in ids
    assert filter_candidates(CATALOG, cuisines=["western"]) == []


def test_seed_is_stable():
    assert seed_for("u1", date(2027, 1, 4)) == seed_for("u1", date(2027, 1, 4))
    assert seed_for("u1", date(2027, 1, 4)) != seed_for("u1", date(2027, 1, 11))


def test_plan_days_deterministic_and_within_limits():
    target = Targets(1800, 90, 220, 55)
    a = plan_days(CATALOG, target, 3, date(2027, 1, 4), seed=7, days=3)
    b = plan_days(CATALOG, target, 3, date(2027, 1, 4), seed=7, days=3)
    sig = lambda w: [(i.dish.id, i.portion) for d in w.days for m in d.meals for i in m.items]  # noqa: E731
    assert sig(a) == sig(b)
    counts: dict[int, int] = {}
    for day in a.days:
        ids = [i.dish.id for m in day.meals for i in m.items]
        assert len(ids) == len(set(ids))  # 같은 날 중복 없음
        for i in ids:
            counts[i] = counts.get(i, 0) + 1
        assert day.macros.protein >= target.protein - 1e-6 or not day.within_tolerance
    assert max(counts.values()) <= MAX_PER_WEEK  # 한 주 2번까지 (모자랄 때만 넓혀요)


def test_meal_prep_repeats_slot_within_batch():
    target = Targets(1800, 90, 220, 55)
    prep = MealPrep(slots=(1,), batch_days=3)  # 점심을 3일분씩
    week = plan_days(CATALOG, target, 3, date(2027, 1, 4), seed=7, days=7, prep=prep)
    lunch = lambda d: [(i.dish.id, i.portion) for i in week.days[d].meals[1].items]  # noqa: E731
    for batch in ((0, 1, 2), (3, 4, 5)):
        first = lunch(batch[0])
        assert first, "반복 끼니가 비면 안 돼요"
        for d in batch[1:]:
            assert lunch(d) == first  # 같은 메뉴, 같은 양
        for d in batch:
            assert week.days[d].meals[1].state == "locked"
    assert week.days[6].meals[0].state == "planned"  # 반복 안 하는 끼니는 그대로
    for day in week.days:
        ids = [i.dish.id for m in day.meals for i in m.items]
        assert len(ids) == len(set(ids))  # 반복 메뉴와 다른 끼니가 겹치지 않아요
        if day.within_tolerance:
            assert day.macros.protein >= target.protein - 1e-6
    # 시험용 메뉴가 적어 밀프렙이 아니어도 모든 날이 맞진 않아요.
    # 밀프렙 때문에 더 나빠지지 않는지만 봐요.
    base = plan_days(CATALOG, target, 3, date(2027, 1, 4), seed=7, days=7)
    assert (
        sum(d.within_tolerance for d in week.days) >= sum(d.within_tolerance for d in base.days) - 1
    )


def test_meal_prep_uses_only_freezable_dishes():
    # 반찬·국 일부를 냉동 비추천으로 두면 반복 끼니에는 나머지만 들어가요.
    no_freeze = {20, 30, 12}
    catalog = [Dish(**{**d.__dict__, "freezable": d.id not in no_freeze}) for d in CATALOG]
    target = Targets(1800, 90, 220, 55)
    prep = MealPrep(slots=(1,), batch_days=3)
    for seed in range(5):
        week = plan_days(catalog, target, 3, date(2027, 1, 4), seed=seed, days=7, prep=prep)
        for d in range(6):  # 두 묶음 (1~3일, 4~6일)
            assert all(i.dish.freezable for i in week.days[d].meals[1].items)
    assert MealPrep(slots=(1,), batch_days=3).freezer_slots(0, 7) == {1}
    assert MealPrep(slots=(1,), batch_days=3).freezer_slots(6, 7) == frozenset()


def test_freezable_rules():
    from app.freezer import TAG_FREEZE_NO, TAG_FREEZE_OK, is_freezable

    assert is_freezable("소고기 무국", [("소고기_한우_양지_생것", 60), ("무_뿌리_생것", 50)])
    assert is_freezable("김치찌개", [("배추김치", 80), ("돼지고기_앞다리_생것", 50)])
    assert is_freezable("닭가슴살 데리야끼구이", [("달걀_전란_생것", 5)])  # 반죽용 조금은 괜찮아요
    assert not is_freezable("닭가슴살 샐러드", [])
    assert not is_freezable("배추김치", [])
    assert not is_freezable("어묵 우동", [])
    assert not is_freezable("돼지고기 두부조림", [])
    assert not is_freezable("제육볶음", [("두부_부침용", 40)])
    assert not is_freezable("소고기덮밥", [("달걀_전란_생것", 50)])
    assert not is_freezable("소고기 무국", [], tags=[TAG_FREEZE_NO])
    assert is_freezable("닭가슴살 샐러드", [], tags=[TAG_FREEZE_OK])


def test_meal_prep_followers():
    prep = MealPrep(slots=(0,), batch_days=3)
    assert list(prep.followers(0, 7)) == [1, 2]
    assert list(prep.followers(1, 7)) == []
    assert list(prep.followers(6, 7)) == []  # 마지막 묶음이 하루뿐이면 반복할 날이 없어요


def test_picker_proposes_by_template():
    picker = RulePicker(by_role(CATALOG), random.Random(1))
    meals, choices = picker.propose_day(day_template(4))
    assert [m.label for m in meals] == ["아침", "점심", "저녁", "간식"]
    snack_choices = [c for c in choices if c.meal_index == 3]
    assert snack_choices and all(
        d.slot_role == "snack" for c in snack_choices for d in c.candidates
    )
    assert all(is_boost(d) for c in picker.boost_choices(meals) for d in c.candidates)


def test_rebalance_keeps_eaten_and_carries_protein():
    eaten = PlanMeal(0, "점심", 0.5, [PlanItem(CATALOG[0], portion=1.0)], state="eaten")
    skipped = PlanMeal(1, "저녁", 0.5, [PlanItem(CATALOG[2])], state="skipped")
    day = PlanDay(meals=[eaten, skipped], targets=Targets(1800, 100, 220, 55))
    result = rebalance_day(day)
    assert eaten.items[0].portion == 1.0
    assert not result.within_tolerance
    assert result.carry_protein_g == 30.0  # 94g 부족해도 30g까지만
    nxt = next_day_targets(day.targets, result.carry_protein_g)
    assert (nxt.protein, nxt.kcal) == (130, 1800)


def test_rebalance_refits_planned_meals(flexible_portions):
    eaten = PlanMeal(0, "점심", 0.5, [PlanItem(CATALOG[12], portion=1.0)], state="eaten")
    dinner = PlanMeal(
        1, "저녁", 0.5, [PlanItem(CATALOG[1]), PlanItem(CATALOG[2]), PlanItem(CATALOG[8])]
    )
    # 저녁을 밥 1.2인분으로 먹으면 딱 맞는 목표
    day = PlanDay(meals=[eaten, dinner], targets=Targets(1046, 65, 105, 39))
    result = rebalance_day(day)
    assert result.within_tolerance and result.carry_protein_g == 0
    assert any(item.portion != 1.0 for item in dinner.items)


def test_shopping_needs_include_family():
    ing = {1: [(100, 100.0), (200, 5.0)], 2: [(100, 50.0)]}
    needs = needs_for([(1, 1.5), (2, 1.0)], ing, household_size=3)
    # 사용자 몫 1.5인분 + 가족 2명 × 1인분
    assert needs[100] == pytest.approx(100 * 3.5 + 50 * 3)
    assert needs[200] == pytest.approx(5 * 3.5)


def test_choose_purchase_least_leftover_then_fewer_units():
    units = [BuyUnit("10구", 500), BuyUnit("30구 한 판", 1500)]
    picks, left = choose_purchase(420, units)
    assert ([(u.label, q) for u, q in picks], left) == ([("10구", 1)], 80)
    picks, _ = choose_purchase(1500, units)
    assert [(u.label, q) for u, q in picks] == [("30구 한 판", 1)]
    # 남는 양이 같으면 봉지 수가 적은 쪽: 40구 = 한 판 + 10구
    picks, left = choose_purchase(1950, units)
    assert ([(u.label, q) for u, q in picks], left) == ([("10구", 1), ("30구 한 판", 1)], 50)


def test_rice_bowls_add_up_without_leftover():
    """즉석밥은 끼니마다 정해진 크기로 먹으니 장보기도 남지 않게 크기를 섞어 사요."""
    units = [
        BuyUnit("작은 공기(130g)", 130),
        BuyUnit("중간 공기(210g)", 210),
        BuyUnit("큰 공기(300g)", 300),
    ]
    picks, left = choose_purchase(300 + 130 + 130 + 210, units)
    assert left == 0
    assert sum(u.grams * q for u, q in picks) == 770
    foods = {1: FoodInfo(1, "쌀밥", "grain")}
    line = build_shopping_list({1: 430}, foods, {1: units})[0]
    assert line.leftover_g == 0
    assert buy_text(line.buy_label, line.buy_qty, 430) == "작은 공기(130g) × 1 + 큰 공기(300g) × 1"


def test_eggs_shown_in_count():
    egg = piece_of([BuyUnit("10구", 500), BuyUnit("30구 한 판", 1500)])
    assert egg == (50, "구")
    assert piece_texts(egg, 420, 80) == ("9구", "1구")
    assert piece_texts(egg, 100, 400) == ("2구", "8구")
    assert piece_texts(egg, 500, 0) == ("10구", None)  # 한 개도 안 남으면 보여주지 않아요
    assert piece_of([BuyUnit("1개(200g)", 200)]) is None
    assert piece_texts(None, 420, 80) == (None, None)


def test_whole_fish_counted_in_maris():
    """오징어·고등어처럼 마리로 사는 재료는 마리(반 마리)로 세요."""
    squid = [BuyUnit("1마리(200g)", 200), BuyUnit("냉동 2마리(400g)", 400)]
    assert piece_of(squid) == (200, "마리")
    assert piece_texts(piece_of(squid), 400, 0) == ("2마리", None)
    mackerel = [BuyUnit("손질 반 마리(150g)", 150), BuyUnit("손질 1마리(300g)", 300)]
    assert piece_of(mackerel) == (300, "마리")
    assert smallest_piece_g(mackerel) == 150
    assert piece_texts(piece_of(mackerel), 450, 0) == ("1.5마리", None)


def test_piece_dishes_use_whole_fish():
    """주재료가 마리로 사는 재료면 그 재료를 한 마리씩 통째로 쓰는 양만 골라요. 조금 쓰면 그대로."""
    from app.planner.catalog import piece_portion_choices

    stir = dish(70, "main", 200, 25, 8, 6, portion_min=0.5, portion_max=2.0)
    # 오징어볶음 1인분 오징어 130g, 한 마리 200g → 1마리(200/130인분), 2마리는 너무 많아 빠져요
    assert piece_portion_choices(stir, {"오징어": 130.0}, {"오징어": 200.0}) == (
        round(200 / 130, 4),
    )
    # 오징어구이 1인분 80g → 한 마리면 2.5인분이라 범위(2인분)를 넘어 정하지 않아요
    assert piece_portion_choices(stir, {"오징어": 80.0}, {"오징어": 200.0}) == ()
    # 파전에 오징어 20g: 주재료가 아니라 정하지 않아요
    assert piece_portion_choices(stir, {"오징어": 20.0, "부추": 50.0}, {"오징어": 200.0}) == ()
    # 고등어 반 마리(150g) 단위: 1인분 150g → 반 마리, 한 마리
    assert piece_portion_choices(stir, {"고등어": 150.0}, {"고등어": 150.0}) == (1.0, 2.0)


def test_family_eats_whole_pieces_too():
    """가족 몫도 정해진 양(1인분에 가장 가까운)으로 세서 장보기에 남는 게 없어요."""
    ing = {1: [(10, 125.0)]}
    needs = needs_for([(1, 2.0)], ing, household_size=2, family_portion={1: 2.0})
    assert needs == {10: pytest.approx(500)}
    assert buy_text("10구", 1, 420) == "10구"
    assert buy_text("10구", 2, 820) == "10구 × 2"


def test_plain_rice_bought_whole():
    """잡곡밥은 쌀·잡곡을 따로 사지 않고 즉석밥 한 재료로 사요."""
    ing = {1: [(10, 140.0), (11, 70.0)]}
    needs = needs_for([(1, 130 / 210)], ing, whole={1: (10, 210.0)})
    assert needs == {10: pytest.approx(130)}


def test_build_shopping_list_groups_and_skips_water():
    foods = {
        1: FoodInfo(1, "달걀", "dairy_egg"),
        2: FoodInfo(2, "양파", "veg"),
        3: FoodInfo(3, "간장", "sauce", is_pantry=True),
        4: FoodInfo(4, "물", "etc"),
        5: FoodInfo(5, "돼지고기", "meat"),
    }
    lines = build_shopping_list(
        {1: 700, 2: 250, 3: 10, 4: 500, 5: 320},
        foods,
        purchase_units={1: [BuyUnit("15구 1판", 900)]},
        count_units={2: 200},
        aisle_order={"veg": 1, "meat": 2, "dairy_egg": 3},
    )
    assert [line.name for line in lines] == ["양파", "돼지고기", "달걀", "간장"]
    by = {line.name: line for line in lines}
    assert by["양파"].buy_qty == 2 and by["돼지고기"].buy_qty == 350
    assert by["달걀"].leftover_g == 200 and by["간장"].pantry


def test_merge_needs_sums_same_buy_name():
    # 101(감자_수미), 102(감자_대지)는 대표 재료 101 한 줄로 합쳐요.
    assert merge_needs({101: 30.0, 102: 20.0, 200: 5.0}, {102: 101}) == {101: 50.0, 200: 5.0}


def test_picker_prefers_dishes_with_known_ingredients():
    picker = RulePicker({}, random.Random(1))
    shared = dish(60, "main", 250, 25, 5, 12, buy_keys=frozenset({"닭고기", "양파"}))
    new = dish(61, "main", 250, 25, 5, 12, buy_keys=frozenset({"연어", "아스파라거스"}))
    assert picker.weight(shared) == picker.weight(new)  # 아직 산 재료가 없으면 같아요
    picker.commit_dishes([dish(62, "side", 80, 3, 8, 4, buy_keys=frozenset({"닭고기", "양파"}))])
    assert picker.weight(shared) > picker.weight(new) * 2


def test_protein_boost_repeat_costs_more():
    """같은 단백질 보충 메뉴를 또 쓰면 최적화 벌점이 붙어 다른 보충 메뉴를 고르게 해요."""
    picker = RulePicker({}, random.Random(1))
    boost = dish(65, "snack", 150, 30, 0, 3, tags=frozenset({"protein_boost"}))
    other = dish(66, "snack", 160, 25, 2, 5, tags=frozenset({"protein_boost"}))
    assert picker.feature_cost(boost) == 0
    picker.commit_dishes([boost])
    assert picker.feature_cost(boost) > 0
    assert picker.feature_cost(other) == 0


def test_picker_starts_from_given_week_foods():
    picker = RulePicker({}, random.Random(1), week_foods={"돼지고기 (앞다리)"})
    pork = dish(63, "main", 250, 25, 5, 12, buy_keys=frozenset({"돼지고기 (앞다리)"}))
    beef = dish(64, "main", 250, 25, 5, 12, buy_keys=frozenset({"소고기 (양지)"}))
    assert picker.weight(pork) > picker.weight(beef)


def test_breakfast_and_lunchbox_slots_use_fitting_dishes():
    # 고기 반찬 12, 한 그릇 40은 아침 비추천, 국 30·31과 한 그릇 41은 도시락 비추천이에요.
    no_breakfast = {12, 40}
    no_lunchbox = {30, 31, 41}
    catalog = [
        Dish(
            **{
                **d.__dict__,
                "breakfast_ok": d.id not in no_breakfast,
                "lunchbox_ok": d.id not in no_lunchbox,
            }
        )
        for d in CATALOG
    ]
    target = Targets(1800, 90, 220, 55)
    for seed in range(5):
        week = plan_days(catalog, target, 3, date(2027, 1, 4), seed=seed, days=7, lunchbox=True)
        for day in week.days:
            assert all(i.dish.breakfast_ok for i in day.meals[0].items)  # 아침
            assert all(i.dish.lunchbox_ok for i in day.meals[1].items)  # 점심 도시락
    # 도시락을 고르지 않으면 점심 조건은 없어요.
    assert label_needs("점심") == frozenset()
    assert label_needs("점심", lunchbox=True) == {"lunchbox"}
    assert label_needs("아침") == {"breakfast"}


def test_meal_fit_rules():
    assert not breakfast_ok("삼겹살라면", 623, 25)
    assert not breakfast_ok("돼지안심 탕수육", 342, 10)
    assert not breakfast_ok("새우와스테이크", 605, 32)
    assert not breakfast_ok("두부오믈렛", 130, 7, tags=["아침비추천"])
    assert breakfast_ok("시금치된장국", 149, 4)
    assert breakfast_ok("두부오믈렛", 130, 7)
    assert breakfast_ok("삼겹살구이", 400, 30, tags=["아침추천"])
    assert not lunchbox_ok("된장국", "soup")
    assert not lunchbox_ok("해물국수", "one_dish")
    assert not lunchbox_ok("버섯매운탕", "one_dish")
    assert not lunchbox_ok("가지나물냉국", "side")
    assert lunchbox_ok("돼지안심 탕수육", "main")
    assert lunchbox_ok("미니 그라탕", "side")
    assert lunchbox_ok("김치볶음밥", "one_dish")
    assert lunchbox_ok("해물국수", "one_dish", tags=["도시락추천"])


def test_cook_effort_rules():
    # 손 많이 가는 조리법은 이름이나 조리 순서로 어려움이에요.
    assert cook_effort("돼지안심 탕수육", buy_count=4) == HARD
    assert cook_effort("호박만두", buy_count=3) == HARD
    assert cook_effort("배깍두기", buy_count=3) == HARD
    assert cook_effort("파인애플떡갈비", buy_count=5) == HARD
    assert cook_effort("양배추버섯말이", buy_count=4) == HARD
    assert cook_effort("단호박구이", buy_count=2, steps=["단호박을 기름에 튀겨 낸다."]) == HARD
    assert cook_effort("고구마빵", buy_count=3, steps=["반죽을 1시간 둔다."]) == HARD
    assert cook_effort("소꼬리국", buy_count=3, steps=["약불에서 2시간 끓여요."]) == HARD
    # 불리거나 담가 두는 시간은 손이 안 가서 어렵다고 보지 않아요
    assert cook_effort("콩밥", buy_count=2, steps=["콩은 하룻밤 불리고 쌀은 씻어요."]) == EASY
    assert cook_effort("보리밥", buy_count=2, steps=["보리는 1시간 넘게 불려요."]) == EASY
    assert cook_effort("채소비빔밥", buy_count=13) == HARD
    assert cook_effort("사골우거지탕", buy_count=4) == HARD
    assert cook_effort("버섯찌개", buy_count=5, prep_minutes=60) == HARD
    # 재료 적고 짧으면 쉬움
    assert cook_effort("두부조림", buy_count=2, prep_minutes=20) == EASY
    assert cook_effort("두부김치", buy_count=3) == EASY
    assert cook_effort("일본식 달걀말이", buy_count=2) == EASY
    # 오븐·재워 두기는 쉬움이 아니고, 재료가 7~11가지면 보통
    assert cook_effort("고등어구이", buy_count=1, steps=["오븐에 15분 굽는다."]) == NORMAL
    assert cook_effort("불고기", buy_count=3, steps=["양념에 30분 재워 둔다."]) == NORMAL
    assert cook_effort("김치찌개", buy_count=8, prep_minutes=30) == NORMAL
    # 태그가 자동 판정보다 먼저예요.
    assert cook_effort("호박만두", buy_count=3, tags=["쉬운요리"]) == EASY
    assert cook_effort("두부조림", buy_count=2, tags=["어려운요리"]) == HARD


def _with_effort(efforts: dict[int, int]) -> list[Dish]:
    return [Dish(**{**d.__dict__, "effort": efforts.get(d.id, EASY)}) for d in CATALOG]


def test_filter_candidates_easy_only_keeps_easy_but_keeps_thin_roles():
    # 반찬(side)은 쉬운 게 넉넉해서 어려운 23·보통 25를 빼요. 국(soup)은 2개뿐이라 그대로.
    extra = [
        dish(23, "side", 90, 5, 8, 4, effort=HARD),
        dish(24, "side", 70, 3, 8, 3, effort=EASY),
        dish(25, "side", 80, 4, 8, 3, effort=NORMAL),
        dish(26, "side", 60, 2, 7, 2, effort=EASY),
    ]
    catalog = _with_effort({30: HARD, 12: NORMAL}) + extra
    ids = {d.id for d in filter_candidates(catalog, easy_only=True)}
    assert 23 not in ids
    assert {30, 31} <= ids  # 남는 국이 너무 적어서 그대로
    assert 25 not in ids  # 쉬운 요리만이라 보통도 빼요 (2026-12-22 검수)
    assert 23 in {d.id for d in filter_candidates(catalog)}  # 옵션을 끄면 그대로


def test_picker_prefers_easy_dishes():
    easy = dish(60, "main", 250, 25, 5, 12, effort=EASY)
    normal = dish(61, "main", 250, 25, 5, 12, effort=NORMAL)
    plain = RulePicker({}, random.Random(1))
    assert plain.weight(easy) == plain.weight(normal)  # 옵션을 끄면 난이도와 상관없어요
    picker = RulePicker({}, random.Random(1), prefer_easy=True)
    assert picker.weight(easy) > picker.weight(normal) * 3


def test_picker_prefers_goal_dishes():
    diet = dish(62, "main", 250, 25, 5, 12, tags=frozenset({"용도_다이어트"}))
    bulk = dish(63, "main", 250, 25, 5, 12, tags=frozenset({"용도_벌크업"}))
    other = dish(64, "main", 250, 25, 5, 12)
    plain = RulePicker({}, random.Random(1))
    assert plain.weight(diet) == plain.weight(bulk) == plain.weight(other)
    cut = RulePicker({}, random.Random(1), goal="diet")
    assert cut.weight(diet) > cut.weight(other) > cut.weight(bulk)
    gain = RulePicker({}, random.Random(1), goal="bulk")
    assert gain.weight(bulk) > gain.weight(other) > gain.weight(diet)
    keep = RulePicker({}, random.Random(1), goal="maintain")
    assert keep.weight(diet) == keep.weight(bulk) == keep.weight(other)  # 반대 방향이 없어요


def test_picker_uses_taste_but_not_for_plain_rice():
    from app.planner.taste import Taste

    liked = dish(65, "main", 250, 25, 5, 12)
    disliked = dish(66, "main", 250, 25, 5, 12)
    rice = dish(67, "staple", 300, 6, 66, 1, tags=frozenset({"기본밥"}))
    taste = Taste({65: 1.0, 66: -1.0, 67: -1.0})
    picker = RulePicker({}, random.Random(1), taste=taste)
    plain = RulePicker({}, random.Random(1))
    assert picker.weight(liked) > plain.weight(liked) > picker.weight(disliked)
    assert picker.weight(rice) == plain.weight(rice)


def test_easy_plan_mostly_uses_easy_dishes():
    # 고기 반찬 10, 반찬 20, 한 그릇 40은 보통 난이도
    catalog = _with_effort({10: NORMAL, 20: NORMAL, 40: NORMAL})
    target = Targets(1800, 90, 220, 55)
    counts = {EASY: 0, NORMAL: 0}
    for seed in range(5):
        week = plan_days(catalog, target, 3, date(2027, 1, 4), seed=seed, days=7, prefer_easy=True)
        for day in week.days:
            for meal in day.meals:
                for item in meal.items:
                    counts[item.dish.effort] += 1
    assert counts[EASY] > counts[NORMAL] * 2


def test_unusual_dish_rules():
    # 창작 요리 말, 낯선 재료, 반찬에 과일, 식약처 레시피의 긴 이름은 낯설어요.
    assert is_unusual("발사믹소스를 곁들인 오리스테이크", "main", "mfds")
    assert is_unusual("딸기소스닭가슴살채소무침", "main", "mfds")
    assert is_unusual("사과 새우 북엇국", "soup", "mfds")
    assert is_unusual("시금치비트무침", "side", "mfds")
    assert is_unusual("돼지고기토마토두부볶음", "side", "mfds")
    # 흔한 집밥은 익숙해요. 굴소스는 흔한 소스, 과일은 간식이면 괜찮아요.
    assert not is_unusual("시금치나물", "side", "mfds")
    assert not is_unusual("청경채 버섯 굴소스볶음", "side", "own")
    assert not is_unusual("과일 샐러드 또띠아", "snack", "mfds")
    assert not is_unusual("버섯청국장찌개열두글자요리", "soup", "mafra")  # 농식품부는 길이 안 봐요
    # 태그가 먼저예요.
    assert not is_unusual("사과 새우 북엇국", "soup", "mfds", tags=["익숙한메뉴"])
    assert is_unusual("시금치나물", "side", "mfds", tags=["낯선메뉴"])


def test_filter_candidates_familiar_only_keeps_thin_roles():
    # 반찬은 익숙한 게 4개 남아서 낯선 23을 빼요. 국은 2개뿐이라 낯설어도 남겨요.
    extra = [dish(23, "side", 90, 5, 8, 4, unusual=True), dish(24, "side", 70, 3, 8, 3)]
    catalog = [Dish(**{**d.__dict__, "unusual": d.id == 30}) for d in CATALOG] + extra
    ids = {d.id for d in filter_candidates(catalog, familiar_only=True)}
    assert 23 not in ids and {30, 31} <= ids
    assert 23 in {d.id for d in filter_candidates(catalog)}


def test_breakfast_template_is_light():
    rice, soup, side, main = (
        ("staple", frozenset()),
        ("soup", frozenset()),
        ("side", frozenset()),
        ("main", frozenset()),
    )
    assert fits_template([rice, soup, side], "breakfast")
    assert fits_template([rice, main], "breakfast")
    assert fits_template([("one_dish", frozenset())], "breakfast")
    assert not fits_template([rice, main, side, soup], "breakfast")  # 아침에 4가지는 무거워요
    assert fits_template([rice, main, side, soup], "meal")
    assert [s.kind for s in day_template(3)] == ["breakfast", "meal", "meal"]
    # 면 요리는 아침에 안 맞아요.
    assert not breakfast_ok("녹차콩국수", 500, 10)
    assert not breakfast_ok("냉메밀소바", 450, 5)


def test_plain_rice_has_no_week_limit_and_is_preferred():
    rice = dish(70, "staple", 310, 6, 68, 1, tags=frozenset({PLAIN_RICE_TAG}))
    fried = dish(71, "staple", 450, 12, 60, 15)
    assert under_week_limit(rice, 10)
    assert under_week_limit(fried, MAX_PER_WEEK - 1)
    assert not under_week_limit(fried, MAX_PER_WEEK)
    picker = RulePicker({}, random.Random(1))
    assert picker.weight(rice) > picker.weight(fried) * 3
    # 이번 주에 이미 나온 메뉴는 가중치가 낮아지지만, 기본 밥은 그대로예요.
    before = picker.weight(fried)
    picker.commit_dishes([fried, rice])
    assert picker.weight(fried) < before * 0.5
    assert picker.weight(rice) > picker.weight(fried) * 3


def test_picker_avoids_unusual_dishes():
    plain = dish(80, "main", 250, 25, 5, 12)
    unusual = dish(81, "main", 250, 25, 5, 12, unusual=True)
    picker = RulePicker({}, random.Random(1))
    assert picker.weight(plain) > picker.weight(unusual) * 5


def test_week_mostly_uses_plain_rice_for_staple():
    catalog = [
        Dish(**{**d.__dict__, "tags": d.tags | {PLAIN_RICE_TAG}}) if d.id == 1 else d
        for d in CATALOG
    ]
    target = Targets(1800, 90, 220, 55)
    staples = []
    for seed in range(5):
        week = plan_days(catalog, target, 3, date(2027, 1, 4), seed=seed, days=7)
        staples += [
            i.dish.id
            for d in week.days
            for m in d.meals
            for i in m.items
            if i.dish.slot_role == "staple"
        ]
    assert staples.count(1) > len(staples) * 0.6


def test_one_plain_rice_per_day_and_varies_across_days():
    """하루에 기본 밥은 한 종류이고, 날마다 바뀌어요 (오늘 흰쌀밥, 내일 콩밥)."""
    white = Dish(**{**CATALOG[0].__dict__, "name": "흰쌀밥", "tags": frozenset({PLAIN_RICE_TAG})})
    beans = Dish(**{**CATALOG[1].__dict__, "name": "콩밥", "tags": frozenset({PLAIN_RICE_TAG})})
    catalog = [white, beans, *CATALOG[2:]]
    target = Targets(1800, 90, 220, 55)
    week = plan_days(catalog, target, 3, date(2027, 1, 4), seed=3, days=3)
    used = []
    for d in week.days:
        rice = {i.dish.id for m in d.meals for i in m.items if PLAIN_RICE_TAG in i.dish.tags}
        assert len(rice) <= 1
        used += list(rice)
        # 같은 밥을 여러 끼니에 써요: 주반찬이 있는 끼니에는 모두 밥이 있어요
        for m in d.meals:
            roles = [i.dish.slot_role for i in m.items]
            if "main" in roles and "one_dish" not in roles:
                assert "staple" in roles, (m.label, roles)
    assert set(used) == {white.id, beans.id}


def test_start_day_uses_given_rice():
    rice = dish(72, "staple", 310, 6, 68, 1, tags=frozenset({PLAIN_RICE_TAG}))
    other = dish(73, "staple", 310, 6, 68, 1, tags=frozenset({PLAIN_RICE_TAG}))
    picker = RulePicker(by_role([rice, other, *CATALOG[2:]]), random.Random(1))
    assert picker.start_day(other) is other
    spec = day_template(3)[1]
    staples = [
        d
        for _ in range(10)  # 한 그릇 요리 틀이 나오면 주식이 없어서 여러 번 봐요
        for c in picker.propose_meal(spec, 1)
        for d in c.candidates
        if d.slot_role == "staple"
    ]
    assert staples and all(d is other for d in staples)


def _named(i, name, role, kcal, p, c, f, foods=(), **kw):
    return Dish(
        id=i,
        name=name,
        slot_role=role,
        per_serving=Macros(kcal, p, c, f),
        main_foods=tuple(foods),
        **kw,
    )


def test_meal_combo_clashes():
    from app.planner.combo import clash

    rice = _named(1, "흰쌀밥", "staple", 310, 6, 68, 1, ["쌀밥"])
    tofu_egg = _named(2, "두부알찜", "main", 200, 15, 5, 12, ["달걀", "두부"])
    tofu = _named(3, "두부조림", "side", 150, 10, 6, 9, ["두부"])
    chicken = _named(4, "닭가슴살 데리야끼구이", "main", 250, 35, 8, 6, ["닭고기"])
    pork = _named(5, "제육볶음", "side", 300, 15, 3, 25, ["돼지고기"])
    rice_cake = _named(6, "떡잡채", "side", 250, 4, 50, 4, ["가래떡"])
    potato = _named(7, "감자조림", "side", 150, 3, 30, 2, ["감자"])
    salad = _named(8, "코울슬로샐러드", "side", 120, 2, 10, 8, ["양배추"], cuisine="western")
    stew = _named(9, "김치찌개", "soup", 180, 12, 8, 10, ["배추김치"])
    bowl = _named(10, "오야코동", "one_dish", 600, 30, 80, 15, ["쌀밥", "닭고기"])
    namul = _named(11, "시금치나물", "side", 60, 3, 6, 3, ["시금치"])
    boost = _named(
        12, "닭가슴살 구이", "main", 240, 46, 0, 5, ["닭고기"], tags=frozenset({"protein_boost"})
    )

    assert clash(tofu_egg, tofu) == "same_food"  # 두부 겹침
    assert clash(chicken, pork) == "two_meat_fish"
    assert clash(rice_cake, potato) == "two_starches"
    assert clash(bowl, rice_cake) == "two_starches"
    assert clash(bowl, pork) == "two_meat_fish"
    assert clash(salad, stew) == "western_with_soup"
    # 기름이 많아 탄수화물 비율이 낮아도 주재료가 감자면 탄수화물 반찬이에요
    oily_potato = _named(14, "감자고추채볶음", "side", 178, 2, 17, 12, ["감자", "고추"])
    tteokbokki = _named(15, "떡볶이", "one_dish", 619, 17, 128, 5, ["떡볶이떡", "어묵"])
    assert clash(tteokbokki, oily_potato) == "two_starches"
    japchae = _named(16, "잡채", "side", 200, 6, 18, 10, ["돼지고기", "당면"])
    assert clash(japchae, oily_potato) == "two_starches"
    assert clash(chicken, oily_potato) is None  # 고기 반찬 + 감자볶음은 흔해요
    # 고기가 둘째 주재료여도 고기 반찬 (첫째가 우유·육수)
    ball = _named(17, "아몬드치킨볼", "main", 300, 25, 10, 15, ["우유", "닭고기"])
    ham = _named(18, "햄 부침", "side", 150, 8, 3, 12, ["햄", "달걀"])
    assert clash(ball, ham) == "two_meat_fish"
    # 두부·달걀 반찬 두 개
    soft_egg = _named(19, "순두부 계란찜", "side", 120, 10, 3, 7, ["순두부", "달걀"])
    tofu_grill = _named(20, "두부 부침", "side", 150, 12, 3, 10, ["두부"])
    assert clash(soft_egg, tofu_grill) == "same_protein"
    egg_roll = _named(21, "맛살 계란말이", "side", 150, 10, 3, 10, ["달걀", "게맛살"])
    egg_steam = _named(22, "달걀찜", "side", 100, 8, 2, 6, ["달걀", "파"])
    assert clash(egg_roll, egg_steam) in ("same_food", "same_protein")
    assert clash(egg_roll, ball) is None  # 게맛살은 고기·생선 반찬으로 안 쳐요
    anchovy = _named(23, "꽈리고추 멸치볶음", "side", 120, 8, 8, 6, ["고추", "멸치"])
    assert clash(ball, anchovy) is None  # 마른 밑반찬은 고기 반찬 옆에 흔해요
    assert clash(chicken, _named(13, "고등어구이", "side", 200, 20, 0, 12, ["고등어"])) in (
        "same_cook_type",
        "two_meat_fish",
    )
    # 자연스러운 조합
    assert clash(rice, chicken) is None
    assert clash(chicken, namul) is None
    assert clash(chicken, tofu) is None  # 고기 + 두부 반찬은 괜찮아요
    assert clash(rice, potato) is None  # 밥 + 감자조림은 흔해요
    assert clash(bowl, namul) is None
    assert clash(pork, boost) == "two_meat_fish"  # 단백질 보충 닭가슴살도 고기로 세요


def test_same_vegetable_and_starch_next_to_rice():
    """청경채덮밥 + 청경채볶음, 밥 + 매시드 포테이토가 한 끼에 나왔어요 (2026-12-25)."""
    from app.planner.combo import clash, is_starchy, key_foods

    plain = frozenset({PLAIN_RICE_TAG})
    rice = _named(1, "흰쌀밥", "staple", 310, 6, 68, 1, ["쌀밥"], tags=plain)
    bowl = _named(2, "소고기 청경채덮밥", "one_dish", 600, 30, 80, 15, ["쌀밥", "소고기", "청경채"])
    greens = _named(3, "청경채볶음", "side", 60, 3, 6, 3, ["청경채", "마늘"])
    assert key_foods(bowl) == {"소고기", "청경채"}
    assert clash(bowl, greens) == "same_food"
    # 마늘이 둘째인 메뉴끼리는 겹친다고 안 봐요. 마늘이 첫째면 봐요
    steak = _named(
        4, "등심 스테이크", "main", 300, 30, 3, 18, ["소고기", "마늘"], cuisine="western"
    )
    greens_w = ["아스파라거스", "마늘"]
    asparagus = _named(5, "아스파라거스볶음", "side", 60, 3, 6, 3, greens_w, cuisine="western")
    assert key_foods(steak) == {"소고기"}
    assert clash(steak, asparagus) is None
    assert key_foods(_named(6, "마늘쫑볶음", "side", 60, 3, 6, 3, ["마늘", "간장"])) >= {"마늘"}
    mashed = _named(7, "매시드 포테이토", "side", 180, 3, 28, 6, ["감자"], cuisine="western")
    braised = _named(8, "감자조림", "side", 150, 3, 30, 2, ["감자"])
    assert clash(rice, mashed) == "rice_with_starch"
    assert clash(rice, braised) is None
    assert clash(steak, mashed) is None  # 스테이크 옆에는 돼요
    leaves = _named(9, "고구마잎무침", "side", 60, 3, 6, 3, ["고구마"])
    assert not is_starchy(leaves)


def test_optimizer_avoids_clashing_side():
    # 고기 반찬 다음 자리의 후보가 "같은 주재료 반찬"과 "나물" 둘이면 나물을 골라요.
    rice = _named(1, "흰쌀밥", "staple", 310, 6, 68, 1, ["쌀밥"])
    chicken = _named(4, "닭가슴살 데리야끼구이", "main", 250, 35, 8, 6, ["닭고기"])
    chicken_side = _named(20, "닭가슴살해파리무침", "side", 120, 15, 5, 3, ["닭고기"])
    namul = _named(11, "시금치나물", "side", 120, 15, 5, 3, ["시금치"])
    day = PlanDay(
        meals=[PlanMeal(0, "점심", 1.0, items=[PlanItem(rice), PlanItem(chicken)])],
        targets=Targets(800, 50, 90, 15),
    )
    solve_day(day, [Choice(meal_index=0, candidates=[chicken_side, namul], required=True)])
    assert [i.dish.id for i in day.meals[0].items][-1] == 11


def test_day_clash_same_protein_and_style_across_meals():
    """같은 날 같은 단백질은 괜찮고, 요리(조리법)까지 같으면 단조로워요."""
    from app.planner.combo import day_clash, protein_family

    chicken_salad = _named(1, "닭가슴살 샐러드", "main", 250, 30, 8, 8, ["닭고기_가슴살"])
    chicken_grill = _named(2, "닭가슴살 구이", "main", 250, 35, 2, 8, ["닭고기_가슴살"])
    thigh_grill = _named(6, "닭다리 구이", "main", 300, 30, 2, 15, ["닭고기_다리"])
    pork = _named(3, "제육 구이", "main", 400, 25, 15, 25, ["돼지고기_앞다리"])
    chicken_side = _named(4, "닭가슴살 구이", "side", 120, 15, 5, 3, ["닭고기"])
    boost = _named(
        5, "닭가슴살 스테이크", "main", 200, 30, 2, 5, ["닭고기"], tags=frozenset({"protein_boost"})
    )
    assert protein_family(chicken_salad) == "chicken"
    assert protein_family(pork) == "pork"
    assert day_clash(chicken_grill, thigh_grill)  # 닭 + 구이 두 번
    assert not day_clash(chicken_salad, chicken_grill)  # 같은 닭이라도 샐러드와 구이는 괜찮아요
    assert not day_clash(chicken_grill, pork)
    assert not day_clash(chicken_grill, chicken_side)  # 반찬은 따지지 않아요
    assert not day_clash(chicken_grill, boost)  # 단백질 보충 메뉴도 빼요


def test_optimizer_avoids_same_protein_for_lunch_and_dinner(flexible_portions):
    rice = _named(1, "흰쌀밥", "staple", 310, 6, 68, 1, ["쌀밥"])
    lunch_main = _named(2, "닭가슴살 샐러드", "main", 250, 30, 8, 8, ["닭고기"])
    chicken = _named(3, "닭가슴살 구이", "main", 250, 30, 8, 8, ["닭고기"])
    beef = _named(4, "소고기 버섯볶음", "main", 250, 30, 8, 8, ["소고기"])
    day = PlanDay(
        meals=[
            PlanMeal(0, "점심", 0.5, items=[PlanItem(rice), PlanItem(lunch_main)]),
            PlanMeal(1, "저녁", 0.5),
        ],
        targets=Targets(1120, 72, 152, 18),
    )
    rice2 = _named(5, "현미밥", "staple", 310, 6, 68, 1, ["현미밥"])
    choices = [
        Choice(meal_index=1, candidates=[rice2], required=True),
        Choice(meal_index=1, candidates=[chicken, beef], required=True),
    ]
    solve_day(day, choices)
    assert 4 in [i.dish.id for i in day.meals[1].items]


def test_fresh_this_week_limits_by_role_and_falls_back():
    from app.planner.rule_picker import fresh_this_week

    main, side, snack = (
        dish(1, "main", 1, 1, 1, 1),
        dish(2, "side", 1, 1, 1, 1),
        dish(3, "snack", 1, 1, 1, 1),
    )
    rice = dish(4, "staple", 1, 1, 1, 1, tags=frozenset({"기본밥"}))
    assert fresh_this_week(main, 0) and not fresh_this_week(main, 1)
    assert fresh_this_week(side, 1) and not fresh_this_week(side, 2)
    assert fresh_this_week(snack, 2) and not fresh_this_week(snack, 3)
    assert fresh_this_week(rice, 9)
    # 고를 메뉴가 모자라면 넓은 기준(2번까지)으로 채워요.
    mains = [dish(10 + i, "main", 250, 25, 5, 10) for i in range(2)]
    picker = RulePicker(by_role(mains), random.Random(1))
    picker.commit_dishes(mains)
    assert {d.id for d in picker.sample("main", k=5)} == {10, 11}
    picker.commit_dishes(mains)
    assert picker.sample("main", k=5) == []


def test_breakfast_prefers_dishes_from_previous_dinner():
    from app.planner.types import NEED_BREAKFAST

    spinach_soup = _named(1, "시금치된장국", "soup", 80, 5, 8, 3, ["시금치"])
    radish_soup = _named(2, "무국", "soup", 80, 5, 8, 3, ["무"])
    fish = _named(3, "고등어구이", "main", 250, 25, 1, 15, ["고등어"])
    stew = _named(4, "고등어조림", "main", 250, 25, 6, 15, ["고등어"])
    picker = RulePicker(by_role([spinach_soup, radish_soup, fish, stew]), random.Random(1))
    dinner = PlanMeal(
        0, "저녁", 1.0, items=[PlanItem(_named(9, "시금치나물", "side", 60, 3, 6, 2, ["시금치"]))]
    )
    picker.note_day([dinner])
    assert picker.weight(spinach_soup, breakfast=True) > 3 * picker.weight(
        radish_soup, breakfast=True
    )
    # 먹기 직전에 굽는 메뉴는 아침에 덜 골라요 (저녁에는 그대로).
    assert picker.weight(fish, breakfast=True) < picker.weight(stew, breakfast=True)
    assert picker.weight(fish) == picker.weight(stew)
    # 아침 자리 후보 뽑기에도 쓰여요.
    picks = Counter(
        picker.sample("soup", k=1, need=frozenset({NEED_BREAKFAST}))[0].id for _ in range(200)
    )
    assert picks[1] > picks[2]


def test_one_dish_at_most_once_a_day_mostly():
    from app.planner.templates import day_template

    cat = CATALOG + [dish(42 + i, "one_dish", 550, 25, 75, 15) for i in range(6)]
    picker = RulePicker(by_role(cat), random.Random(3))
    both = 0
    for _ in range(200):
        _, choices = picker.propose_day(day_template(2))
        kinds = {
            c.meal_index for c in choices if any(d.slot_role == "one_dish" for d in c.candidates)
        }
        both += kinds == {0, 1}
    assert both < 10


def test_cook_effort_not_easy_words_and_lunchbox_egg_steam():
    assert cook_effort("생선전", buy_count=3) == NORMAL
    assert cook_effort("칠리새우", buy_count=4) == NORMAL
    assert cook_effort("버섯잡채", buy_count=5) == NORMAL
    assert cook_effort("시금치나물", buy_count=2) == EASY
    assert not lunchbox_ok("유부 달걀찜", "side")
    assert not lunchbox_ok("두부알찜", "main")
    assert lunchbox_ok("표고버섯쇠고기찜", "side")


def test_review_dishes_are_not_easy_or_lunchbox():
    """2026-12-22 검수: 쉬운 요리·점심 도시락 식단에 나온 메뉴들."""
    for name in ("가자미구이", "소고기 우엉조림", "팔보채", "경장육슬", "낙지볶음", "오징어볶음"):
        assert cook_effort(name, buy_count=3) > EASY, name
    for name, role in (
        ("팔보채", "main"),
        ("경장육슬", "main"),
        ("중국식 볶음면", "one_dish"),
        ("중국식 가지볶음", "side"),
        ("낙지덮밥", "one_dish"),
        ("어향가지", "side"),
    ):
        assert not lunchbox_ok(name, role), name
    assert lunchbox_ok("굴소스 닭고기볶음", "main")  # 굴소스는 해물이 아니에요
    assert lunchbox_ok("돼지고기 김치볶음", "main")


# ── 남은 재료 쓰기·보관 기간 ──────────────────────────────────────────


def _cabbage(i, grams, keep=14):
    return dish(
        i,
        "side",
        80,
        3,
        8,
        4,
        buy_keys=frozenset({"배추"}),
        buy_amounts=(BuyAmount("배추", grams, pack_g=1500.0, keep_days=keep),),
    )


def test_picker_avoids_buying_a_big_pack_for_a_little():
    picker = RulePicker({}, random.Random(1))
    little = _cabbage(70, 4.0)  # 4g 쓰려고 반 포기(1.5kg) 사기
    plain = dish(71, "side", 80, 3, 8, 4)
    assert picker.weight(little) < picker.weight(plain) * 0.01


def test_picker_prefers_dishes_that_use_leftovers():
    picker = RulePicker({}, random.Random(1))
    picker.start_day()
    picker.commit_dishes([_cabbage(72, 300.0)])  # 1.5kg 사서 300g 썼어요
    assert picker.have("배추") == 1200.0
    again = _cabbage(73, 300.0)
    other = dish(74, "side", 80, 3, 8, 4, buy_keys=frozenset({"시금치"}))
    assert picker.weight(again) > picker.weight(other) * 5


def test_leftovers_past_shelf_life_do_not_count():
    picker = RulePicker({}, random.Random(1))
    picker.start_day()  # 0일째에 장을 봐요
    picker.commit_dishes([_cabbage(75, 300.0, keep=3)])
    for _ in range(3):
        picker.start_day()
    assert picker.today == 3 and picker.have("배추") == 0.0  # 3일까지만 쓸 수 있어요


def test_picker_avoids_perishables_late_in_the_week():
    picker = RulePicker({}, random.Random(1))
    sprouts = dish(
        76,
        "side",
        80,
        3,
        8,
        4,
        buy_amounts=(BuyAmount("콩나물", 50.0, pack_g=300.0, keep_days=3),),
    )
    early = picker.weight(sprouts)
    for _ in range(6):
        picker.start_day()  # 5일째 (장은 0일째에 한 번)
    assert picker.weight(sprouts) < early * 0.1


def test_picker_starts_from_leftovers_of_the_last_plan():
    picker = RulePicker({}, random.Random(1), start_stock={"배추": [(5, 800.0)]})
    picker.start_day()
    assert picker.have("배추") == 800.0
    assert "배추" in picker.week_foods
    spinach = dish(78, "side", 80, 3, 8, 4, buy_amounts=(BuyAmount("시금치", 300.0, pack_g=300.0),))
    assert picker.weight(_cabbage(77, 300.0)) > picker.weight(spinach) * 5


# ── 이번 주 장바구니 ────────────────────────────────────────────────


def _bought(i, role, keys, kcal=200, p=20):
    return dish(
        i,
        role,
        kcal,
        p,
        10,
        8,
        buy_keys=frozenset(keys),
        buy_amounts=tuple(BuyAmount(k, 100.0, pack_g=300.0) for k in keys),
    )


def test_basket_prefers_dishes_sharing_ingredients():
    """닭·양파 두 재료로 만드는 메뉴가 많으면, 저마다 다른 재료가 드는 메뉴보다 먼저 골라요."""
    from app.planner.basket import Need, pick_basket
    from app.planner.types import COMMON_KEYS

    shared = [_bought(100 + n, "main", {"닭", "양파"}) for n in range(4)]
    lonely = [_bought(200 + n, "main", {f"재료{n}", f"채소{n}"}) for n in range(4)]
    picker = RulePicker({}, random.Random(1))
    keys, dishes = pick_basket(shared + lonely, picker, [Need("main", 4)], random.Random(1))
    assert keys - COMMON_KEYS == {"닭"}  # 양파는 흔한 양념 채소라 늘 있어요
    assert {d.id for d in dishes} == {d.id for d in shared}


def test_basket_keeps_leftovers_and_two_rice_types():
    from app.planner.basket import Need, pick_basket

    rice = [_bought(300 + n, "staple", {f"쌀{n}"}, 300, 6) for n in range(4)]
    rice = [Dish(**{**r.__dict__, "tags": frozenset({PLAIN_RICE_TAG})}) for r in rice]
    mains = [_bought(400, "main", {"시금치"}), _bought(401, "main", {"두부"})]
    picker = RulePicker({}, random.Random(1))
    keys, dishes = pick_basket(
        rice + mains, picker, [Need("main", 1)], random.Random(1), start_keys={"시금치"}
    )
    assert "두부" not in keys  # 남은 시금치로 만드는 메뉴로 채워요
    assert sum(1 for d in dishes if d.slot_role == "staple") == 2


def test_common_vegetables_are_not_counted_as_new_food():
    """마늘·양파·대파·참깨는 새로 살 재료로 세지 않아요 (양념한 요리가 불리하지 않게)."""
    from app.planner.basket import Need, pick_basket

    picker = RulePicker({}, random.Random(1), week_foods={"두부"})
    plain = dish(410, "main", 200, 20, 10, 8, buy_keys=frozenset({"두부"}))
    seasoned = dish(411, "main", 200, 20, 10, 8, buy_keys=frozenset({"두부", "대파", "마늘"}))
    assert picker.weight(seasoned) == picker.weight(plain)
    # 장바구니에서도 두부만 담으면 두 메뉴를 다 만들 수 있어요
    _, dishes = pick_basket([plain, seasoned], picker, [Need("main", 2)], random.Random(1))
    assert {d.id for d in dishes} == {410, 411}


def test_recent_dishes_rest_before_they_come_back():
    """최근 먹은 메인은 14일, 반찬은 7일 쉬어요. 기본 밥은 쉬지 않아요."""
    from app.planner.candidates import drop_resting

    start = date(2026, 12, 24)
    mains = [dish(i, "main", 250, 25, 5, 12) for i in range(1, 21)]
    sides = [dish(i, "side", 80, 3, 8, 4) for i in range(101, 121)]
    rice = dish(200, "staple", 300, 6, 65, 1, tags=frozenset({PLAIN_RICE_TAG}))
    boost = frozenset({PROTEIN_BOOST_TAG})
    snacks = [dish(i, "snack", 150, 12, 5, 8, tags=boost) for i in range(301, 320)]
    snacks.append(dish(320, "snack", 150, 2, 30, 1))
    eaten = {
        1: start - timedelta(days=14),
        2: start - timedelta(days=15),
        101: start - timedelta(days=7),
        102: start - timedelta(days=8),
        103: start + timedelta(days=1),  # 지우고 다시 만드는 식단
        200: start - timedelta(days=1),
        301: start - timedelta(days=3),  # 단백질 보충 간식은 바로 앞 식단만
        302: start - timedelta(days=4),
        320: start - timedelta(days=1),  # 보통 간식은 안 쉬어요
    }
    dishes = [*mains, *sides, rice, *snacks]
    gone = {d.id for d in dishes} - {d.id for d in drop_resting(dishes, eaten, start)}
    assert gone == {1, 101, 103, 301}


def test_resting_dishes_come_back_only_when_targets_need_them():
    """쉬는 메뉴는 목표를 못 맞춘 날에만 다시 써요."""
    start = date(2027, 1, 4)
    strong = [d for d in CATALOG if d.per_serving.protein >= 15]  # 단백질이 넉넉한 메뉴가 쉬는 중
    weak = [d for d in CATALOG if d not in strong]
    weak += [dish(90 + n, "main", 180, 8, 12, 10) for n in range(3)]
    resting = {d.id for d in strong}

    def used(target: Targets, full) -> tuple[set[int], bool]:
        week = plan_days(weak, target, 3, start, seed=7, days=1, full=full)
        day = week.days[0]
        return {i.dish.id for m in day.meals for i in m.items}, day.within_tolerance

    hard = Targets(1700, 110, 190, 55)
    assert not used(hard, None)[1]
    ids, ok = used(hard, weak + strong)
    assert ok and ids & resting
    easy = Targets(1400, 35, 220, 38)
    ids, ok = used(easy, weak + strong)
    assert ok and not ids & resting


def test_resting_is_skipped_when_few_dishes_are_left():
    """알레르기 등으로 고를 메뉴가 적으면 그 역할은 쉬게 하지 않아요 (식단이 나와야 해요)."""
    from app.planner.candidates import MIN_KEPT_AFTER_REST, drop_resting

    start = date(2026, 12, 24)
    mains = [dish(i, "main", 250, 25, 5, 12) for i in range(1, MIN_KEPT_AFTER_REST + 1)]
    assert drop_resting(mains, {1: start - timedelta(days=1)}, start) == mains


def test_picker_uses_unseen_dish_before_repeating():
    """재료·조리법이 비슷한 메뉴만 남아도, 이미 나온 메뉴보다 안 나온 메뉴를 먼저 내놓아요."""
    names = ("돼지안심 간장볶음", "돼지안심 고추장볶음", "돼지안심 된장볶음")
    pork = [
        Dish(
            id=700 + n,
            name=name,
            slot_role="main",
            per_serving=Macros(250, 25, 5, 12),
            main_foods=("돼지고기",),
        )
        for n, name in enumerate(names)
    ]
    picker = RulePicker({"main": pork}, random.Random(1), days=3)
    picker.start_day()
    picker.commit_dishes([pork[0]])
    picker.start_day()
    picker.start_day()  # 이틀 뒤라 간격(MIN_REPEAT_GAP_DAYS)만 보면 다시 나올 수 있는 날
    assert {d.id for d in picker.sample("main")} == {701, 702}


def test_low_use_keys_finds_big_packs_used_a_little():
    from app.planner.basket import low_use_keys

    lotus = dish(
        500,
        "side",
        60,
        2,
        10,
        1,
        buy_keys=frozenset({"연근"}),
        buy_amounts=(BuyAmount("연근", 60.0, pack_g=500.0),),
    )
    onion = dish(
        501,
        "side",
        60,
        2,
        10,
        1,
        buy_keys=frozenset({"양파"}),
        buy_amounts=(BuyAmount("양파", 180.0, pack_g=200.0),),
    )
    assert low_use_keys([(lotus, 1.0), (onion, 1.0)]) == {"연근"}


def test_long_keep_leftovers_are_not_waste():
    """다진마늘처럼 냉장으로 오래 두는 재료는 한 봉을 사서 조금 써도 낭비로 치지 않아요."""
    from app.planner.basket import low_use_keys

    def garlic(i, long_keep):
        return dish(
            i,
            "side",
            60,
            2,
            10,
            1,
            buy_keys=frozenset({"마늘"}),
            buy_amounts=(BuyAmount("마늘", 10.0, pack_g=200.0, long_keep=long_keep),),
        )

    picker = RulePicker({}, random.Random(1))
    assert picker.weight(garlic(600, True)) > picker.weight(garlic(601, False)) * 3
    assert low_use_keys([(garlic(600, True), 1.0)]) == set()


def test_meat_by_half_geun_or_by_weight():
    """생고기는 반 근(300g)·한 근(600g)으로, 맞지 않으면 정육 코너에서 100g 단위로 사요."""
    from app.planner.shopping import BY_WEIGHT_LABEL, BuyUnit

    units = [
        BuyUnit("1팩(500g)", 500.0),
        BuyUnit("반 근(300g)", 300.0),
        BuyUnit("한 근(600g)", 600.0),
        BuyUnit(BY_WEIGHT_LABEL, 100.0),
    ]
    foods = {1: FoodInfo(id=1, name="돼지고기_앞다리_생것", aisle_code="meat", is_pantry=False)}
    pick = lambda g: build_shopping_list({1: g}, foods, {1: units})[0]  # noqa: E731
    assert (pick(280).buy_label, pick(280).buy_qty) == ("반 근(300g)", 1)
    assert (pick(590).buy_label, pick(590).buy_qty) == ("한 근(600g)", 1)
    assert (pick(130).buy_label, pick(130).buy_qty) == (BY_WEIGHT_LABEL, 200.0)
    assert pick(130).leftover_g == 70.0


def test_buy_label_merges_same_item_pack_sizes():
    one = BuyUnit("즉석밥 1개(210g)", 210)
    six = BuyUnit("즉석밥 6개(1.26kg)", 1260)
    assert buy_label_of([(one, 2), (six, 1)]) == ("즉석밥 8개 (6개입 + 낱개 2)", 1)
    assert buy_label_of([(BuyUnit("30구", 1500), 1), (BuyUnit("10구", 500), 1)]) == (
        "40구 (30구 + 10구)",
        1,
    )
    # 이름이 다른 단위는 그대로 이어 적어요
    small = BuyUnit("작은 공기(130g)", 130)
    big = BuyUnit("큰 공기(300g)", 300)
    assert buy_label_of([(small, 1), (big, 1)])[0] == "작은 공기(130g) × 1 + 큰 공기(300g) × 1"


def test_day_same_food_needs_same_style():
    from app.planner.combo import day_same_food, feature_foods

    wrap = _named(1, "양배추쌈", "side", 60, 3, 10, 1, ["양배추", "마늘"])
    stir = _named(2, "양배추볶음", "side", 80, 3, 9, 4, ["양배추", "양파"])
    pork_stir = _named(3, "돼지고기 양배추볶음", "main", 300, 20, 9, 14, ["양배추", "돼지고기"])
    onion = _named(4, "양파볶음", "side", 70, 2, 10, 3, ["양파", "마늘"])
    boost = _named(
        5, "양배추 볶음", "side", 50, 3, 8, 0, ["양배추"], tags=frozenset({"protein_boost"})
    )
    assert feature_foods(wrap) == {"양배추"}
    assert day_same_food(stir, pork_stir)  # 양배추 + 볶음 두 번
    assert not day_same_food(wrap, stir)  # 같은 양배추라도 쌈과 볶음은 괜찮아요
    assert not day_same_food(stir, onion)  # 마늘·양파는 겹쳐도 괜찮아요
    assert not day_same_food(stir, boost)


def test_cook_style_by_name():
    from app.planner.combo import cook_style

    assert cook_style(_named(1, "양배추 쌈과 쌈장", "side", 60, 3, 10, 1)) == "side"
    assert cook_style(_named(1, "양배추쌈", "side", 60, 3, 10, 1)) == "생채소"
    assert cook_style(_named(2, "돼지고기 양배추볶음", "main", 300, 20, 9, 14)) == "볶음"
    assert cook_style(_named(3, "김치볶음밥", "one_dish", 500, 15, 70, 15)) == "밥"
    assert cook_style(_named(4, "감자미역국", "soup", 80, 3, 9, 3)) == "국"
    assert cook_style(_named(5, "된장찌개", "soup", 120, 8, 9, 5)) == "찌개"


def test_picker_reuses_food_with_other_style():
    """적은 재료로 다양하게: 다른 조리법은 거의 그대로, 같은 조리법은 크게 낮춰요."""
    wrap = _named(1, "양배추쌈", "side", 60, 3, 10, 1, ["양배추"])
    stir = _named(2, "양배추볶음", "side", 80, 3, 9, 4, ["양배추"])
    pork_stir = _named(3, "돼지고기 양배추볶음", "side", 80, 3, 9, 4, ["양배추"])
    spinach = _named(4, "시금치나물", "side", 60, 3, 6, 3, ["시금치"])

    def ratio(picker):
        return picker.weight(stir) / picker.weight(spinach)

    base = ratio(RulePicker({}, random.Random(1)))
    other = RulePicker({}, random.Random(1))
    other.commit_dishes([wrap])
    same = RulePicker({}, random.Random(1))
    same.commit_dishes([pork_stir])
    assert ratio(other) > base * 0.8
    assert ratio(same) < base * 0.35


def test_picker_spaces_same_dish():
    """같은 메뉴는 이틀 넘게 띄워서만 다시 골라요 (띄울 메뉴가 있을 때)."""
    a = _named(1, "볶음우동", "one_dish", 500, 20, 70, 12, ["우동"])
    b = _named(2, "짜장덮밥", "one_dish", 600, 20, 90, 15, ["돼지고기"])
    picker = RulePicker({"one_dish": [a, b]}, random.Random(1))
    picker.start_day()
    picker.commit_dishes([a])  # 0일
    picker.start_day()  # 1일
    assert not picker.spaced(a)
    assert [d.id for d in picker.sample("one_dish", k=1)] == [2]
    picker.start_day()  # 2일
    assert picker.spaced(a)


def test_short_plan_counts_same_food_and_style_as_same_dish():
    stir = _named(1, "양배추볶음", "side", 80, 3, 9, 4, ["양배추"])
    pork_stir = _named(2, "돼지고기 양배추볶음", "side", 80, 3, 9, 4, ["양배추"])
    short = RulePicker({}, random.Random(1), days=3)
    short.commit_dishes([pork_stir])
    assert short.used_count(stir) == 1  # 3일 식단: 같은 요리로 세요
    week = RulePicker({}, random.Random(1), days=7)
    week.commit_dishes([pork_stir])
    assert week.used_count(stir) == 0  # 7일 식단: 가중치로만 낮춰요


def test_picker_prefers_beef_radish_soup():
    """뭇국보다 소고기 뭇국이 더 자주 나와요."""
    from dataclasses import replace

    base = dish(70, "soup", 120, 10, 5, 6)
    beef = replace(base, id=71, name="소고기 뭇국")
    plain = replace(base, id=72, name="뭇국")
    picker = RulePicker({}, random.Random(1))
    assert picker.weight(beef) > picker.weight(plain) * 5


def test_picker_mixes_cuisines_and_avoids_recent_foods():
    """메뉴 목록은 한식이 많아서, 한식은 낮추고 다른 요리 종류를 올려 고루 섞어요.
    앞 식단의 주재료가 든 메뉴도 덜 골라요."""
    from dataclasses import replace

    base = dish(80, "main", 250, 25, 5, 12, main_foods=("돼지고기",))
    korean = replace(base, id=81, cuisine="korean")
    japanese = replace(base, id=82, cuisine="japanese")
    picker = RulePicker({}, random.Random(1))
    assert picker.weight(japanese) > picker.weight(korean) * 3

    prev = replace(korean, id=83)
    again = RulePicker({"main": [prev]}, random.Random(1), recent_ids=[prev.id])
    assert feature_foods(korean)
    assert again.weight(korean) < picker.weight(korean)


def test_one_meal_one_cuisine():
    """한 끼 안에서는 한식·중식·일식·양식을 섞지 않아요. 기본 밥·간식은 어디나 괜찮아요."""
    from app.planner.combo import clash

    rice = _named(1, "흰쌀밥", "staple", 310, 6, 68, 1, ["쌀밥"], tags=frozenset({PLAIN_RICE_TAG}))
    kimchi_stew = _named(2, "김치찌개", "soup", 200, 12, 8, 10, ["배추김치"])
    tamago = _named(3, "아지타마고", "side", 150, 12, 2, 10, ["달걀"], cuisine="japanese")
    mapo = _named(4, "마파두부", "main", 300, 18, 10, 18, ["두부"], cuisine="chinese")
    boost_tag = frozenset({PROTEIN_BOOST_TAG})
    boost = _named(5, "삶은 달걀", "snack", 80, 7, 1, 5, ["달걀"], tags=boost_tag)
    tofu = _named(6, "두부 구이", "side", 150, 15, 3, 9, ["두부"], tags=boost_tag)
    pasta = _named(7, "알리오올리오", "one_dish", 600, 15, 80, 22, ["파스타"], cuisine="western")
    assert clash(kimchi_stew, tamago) == "mixed_cuisine"
    assert clash(mapo, tamago) == "mixed_cuisine"
    assert clash(rice, mapo) is None
    assert clash(boost, mapo) is None
    # 단백질 보충 메뉴라도 반찬이면 자기 분류를 따라요
    assert clash(tofu, pasta) is not None


def test_whole_portions_add_a_dish_instead():
    """메뉴는 1인분으로만 넣고, 모자라면 0.7·1.8인분 대신 메뉴를 하나 더 골라요."""
    rice = _named(1, "흰쌀밥", "staple", 310, 6, 68, 1, ["쌀밥"])
    main = _named(2, "닭가슴살 구이", "main", 250, 40, 5, 8, ["닭고기"])
    side = _named(3, "시금치무침", "side", 60, 3, 6, 3, ["시금치"])
    extra = _named(4, "두부조림", "side", 200, 15, 8, 12, ["두부"])
    day = PlanDay(
        meals=[PlanMeal(0, "점심", 1.0)],
        targets=Targets(820, 64, 87, 24),
    )
    choices = [
        Choice(0, [rice]),
        Choice(0, [main]),
        Choice(0, [side]),
        Choice(0, [extra], required=False),
    ]
    solve_day(day, choices)
    items = day.meals[0].items
    assert {i.dish.id for i in items} == {1, 2, 3, 4}
    assert all(i.portion == 1.0 for i in items)


def test_same_food_never_in_one_meal_even_if_targets_want_it():
    """같은 주재료 두 메뉴(토마토 계란볶음 + 토마토 달걀볶음)는 한 끼에 안 놓아요."""
    rice = _named(1, "흰쌀밥", "staple", 310, 6, 68, 1, ["쌀밥"], tags=frozenset({PLAIN_RICE_TAG}))
    a = _named(2, "토마토 달걀볶음", "main", 250, 14, 10, 16, ["토마토", "달걀"], cuisine="chinese")
    b = _named(3, "토마토 계란볶음", "side", 150, 8, 6, 10, ["토마토", "달걀"], cuisine="chinese")
    c = _named(4, "청경채 볶음", "side", 60, 2, 6, 3, ["청경채"], cuisine="chinese")
    day = PlanDay(meals=[PlanMeal(0, "점심", 1.0)], targets=Targets(710, 28, 84, 29))
    choices = [
        Choice(0, [rice]),
        Choice(0, [a]),
        Choice(0, [b, c], required=False),
    ]
    solve_day(day, choices)
    ids = {i.dish.id for i in day.meals[0].items}
    assert not {2, 3} <= ids
