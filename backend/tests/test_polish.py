"""하루 식단의 흠 점수(planner/quality.py)와 다 짠 하루 다듬기(planner/polish.py)."""

import random

from app.planner.candidates import by_role
from app.planner.llm_prompt import slot_targets
from app.planner.optimizer import within_tolerance
from app.planner.polish import polish_day
from app.planner.quality import EMPTY_MEAL, day_flaws
from app.planner.rule_picker import RulePicker, boost_ok
from app.planner.templates import PLAIN_RICE_TAG, PROTEIN_BOOST_TAG, day_template
from app.planner.types import Dish, Macros, PlanDay, PlanItem, PlanMeal, Targets
from app.planner.week import day_score


def dish(i, name, role, foods, kcal=60, p=3, c=8, f=2, veg=0.0, tags=()) -> Dish:
    return Dish(
        id=i, name=name, slot_role=role, per_serving=Macros(kcal, p, c, f), veg_g=veg,
        main_foods=tuple(foods), buy_keys=frozenset(foods), tags=frozenset(tags),
    )  # fmt: skip


RICE = dish(1, "흰쌀밥", "staple", ["쌀"], 300, 6, 66, 1, tags=[PLAIN_RICE_TAG])
PORK = dish(10, "돼지 안심 구이", "main", ["돼지고기"], 250, 30, 5, 10)
BEEF = dish(11, "소고기 볶음", "main", ["소고기"], 250, 30, 5, 10)
SALMON = dish(12, "연어 구이", "main", ["연어"], 250, 30, 5, 10)
EGG1 = dish(20, "계란말이", "side", ["달걀"], 60, 3, 8, 2)
EGG2 = dish(21, "계란 장조림", "side", ["달걀"], 60, 3, 8, 2)
SPINACH = dish(30, "시금치나물", "side", ["시금치"], veg=100)
RADISH = dish(31, "무나물", "side", ["무"], veg=100)
CUCUMBER = dish(32, "오이무침", "side", ["오이"], veg=100)
MUSHROOM = dish(33, "버섯볶음", "side", ["느타리버섯"], veg=100)
ALL = [RICE, PORK, BEEF, SALMON, EGG1, EGG2, SPINACH, RADISH, CUCUMBER, MUSHROOM]


def _day(lunch, dinner, fixed_lunch=False) -> PlanDay:
    meals = [
        PlanMeal(0, "점심", 0.5, [PlanItem(d, fixed=fixed_lunch) for d in lunch], max_dishes=3),
        PlanMeal(1, "저녁", 0.5, [PlanItem(d) for d in dinner], max_dishes=3),
    ]
    total = Macros()
    for d in [*lunch, *dinner]:
        total = total + d.per_serving
    return PlanDay(meals=meals, targets=total, within_tolerance=True)


def _picker(dishes=ALL, recent=(), swap=ALL) -> RulePicker:
    picker = RulePicker(by_role(dishes), random.Random(3), recent, days=3, solo=True)
    picker.swap_pool = by_role(swap)
    return picker


def _polish(picker, day):
    return polish_day(picker, day, 0.0, None, lambda d, o: day_score(picker, d, o))[1]


def _ids(day, meal):
    return [i.dish.id for i in day.meals[meal].items]


def test_flaws_count_what_makes_a_day_hard_to_eat():
    good = _day([RICE, PORK, SPINACH], [RICE, BEEF, RADISH])
    assert day_flaws(_picker(), good) == 0
    worse = {
        "채소 없는 끼니": _day([RICE, PORK, EGG1], [RICE, BEEF, RADISH]),
        "같은 고기": _day([RICE, PORK, SPINACH], [RICE, PORK, RADISH]),
        "달걀 두 번": _day([RICE, PORK, SPINACH, EGG1], [RICE, BEEF, RADISH, EGG2]),
        "반찬 네 가지": _day([RICE, PORK, SPINACH, CUCUMBER, MUSHROOM], [RICE, BEEF, RADISH]),
    }
    for why, day in worse.items():
        assert day_flaws(_picker(), day) >= 1, why
    # 앞 식단에 나온 메뉴를 또
    assert day_flaws(_picker(recent=[PORK.id]), good) > 0


def test_empty_meal_is_the_worst_flaw():
    """메뉴가 없는 끼니를 흠 0으로 치면 다듬기가 반찬을 빼다가 끼니를 비워요."""
    assert day_flaws(_picker(), _day([RICE], [RICE, BEEF, RADISH])) >= EMPTY_MEAL


def test_polish_swaps_one_dish_and_keeps_the_target():
    day = _day([RICE, PORK, SPINACH, EGG1], [RICE, BEEF, RADISH, EGG2])
    new = _polish(_picker(), day)
    assert not new.flaws
    assert within_tolerance(new.macros, new.targets)
    assert not {EGG1.id, EGG2.id} <= {*_ids(new, 0), *_ids(new, 1)}


def test_polish_swaps_two_dishes_when_one_breaks_the_target():
    """단백질이 빠듯하면 반찬을 채소로 바꾸면서 주반찬도 단백질이 많은 걸로 바꿔야 해요."""
    anchovy = dish(40, "멸치볶음", "side", ["멸치"], 60, 13, 3, 2)
    chicken = dish(41, "닭가슴살 볶음", "main", ["닭고기"], 250, 41, 5, 10)
    pool = [RICE, PORK, BEEF, SPINACH, RADISH, CUCUMBER, anchovy, chicken]
    day = _day([RICE, PORK, anchovy], [RICE, BEEF, RADISH])
    new = _polish(_picker(pool, swap=pool), day)
    assert not new.flaws
    assert new.macros.protein >= day.targets.protein
    assert chicken.id in {*_ids(new, 0), *_ids(new, 1)}


def test_polish_only_uses_the_given_dishes_and_leaves_fixed_meals():
    """알레르기 등으로 거른 메뉴는 후보 목록에 없으니, 목록 밖 메뉴가 들어오면 안 돼요."""
    allowed = [d for d in ALL if d is not MUSHROOM]
    for _ in range(5):
        day = _day([RICE, PORK, SPINACH], [RICE, PORK, SPINACH], fixed_lunch=True)
        new = _polish(_picker(allowed, swap=allowed), day)
        assert _ids(new, 0) == [RICE.id, PORK.id, SPINACH.id]
        assert MUSHROOM.id not in _ids(new, 1)


def test_boosts_that_do_not_fit_a_rice_meal():
    tags = [PROTEIN_BOOST_TAG]
    whites = dish(50, "달걀흰자 스크램블", "snack", ["달걀"], tags=tags)
    yogurt = dish(51, "그릭요거트와 아몬드", "snack", ["그릭요거트"], tags=tags)
    assert boost_ok(whites, "점심", "muscle") and not boost_ok(whites, "점심", "maintain")
    assert not boost_ok(yogurt, "저녁", "maintain") and boost_ok(yogurt, "간식", "maintain")
    # 보통 메뉴로 단백질 목표를 못 맞춘 날에는 둘 다 써요 (목표가 먼저)
    assert boost_ok(whites, "점심", "maintain", last=True)
    assert boost_ok(yogurt, "저녁", "maintain", last=True)


def test_slot_targets_leave_out_the_logged_breakfast():
    slots = day_template(3)
    got = slot_targets(slots, Targets(2000, 120, 240, 60), {0: Macros(400, 20, 50, 12)})
    assert set(got) == {1, 2}
    assert round(sum(m.kcal for m in got.values())) == 1600
    assert round(sum(m.protein for m in got.values())) == 100
