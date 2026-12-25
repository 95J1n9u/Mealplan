"""AI 메뉴 고르기: 검사기, 대체 경로, 프롬프트, 기록 (실제 Claude 대신 FakeLLM)."""

import asyncio
import json
from datetime import date, timedelta
from types import SimpleNamespace

import anthropic
import pytest
from hypothesis import given, settings
from hypothesis import strategies as st

from app.planner import llm as llm_mod
from app.planner.ai_week import pick_alternatives, plan_week_ai
from app.planner.candidates import filter_candidates
from app.planner.llm import AnthropicLLM, LLMResult
from app.planner.llm_prompt import (
    REQUEST_NOTE_MAX,
    AlternativePick,
    DayPick,
    MealPick,
    WeekPick,
    WeekRequest,
    build_system_prompt,
    build_user_message,
    catalog_line,
    core_food_menus,
)
from app.planner.templates import day_template, fits_template
from app.planner.types import Dish, Macros, PlanItem, Targets
from app.planner.validator import validate_week


def dish(i, role, kcal, p, c, f, **kw):
    return Dish(id=i, name=f"메뉴{i}", slot_role=role, per_serving=Macros(kcal, p, c, f), **kw)


# 메뉴가 넉넉해야 한 주 횟수 제한(주식·주반찬·국 1번, 반찬 2번) 안에서 다시 채울 수 있어요.
CATALOG = (
    [dish(101 + i, "staple", 280 + 7 * i, 5 + i % 3, 62 + i, 1 + i % 2) for i in range(21)]
    + [
        dish(
            201 + i,
            "main",
            250 + 10 * i,
            24 + i,
            4 + i % 5,
            10 + i % 4,
            food_ids=frozenset({1000 + i}),
        )
        for i in range(21)
    ]
    # 채소 반찬 (채소 양이 없으면 모든 끼니가 채소 없는 끼니라 엔진이 AI 메뉴를 자꾸 바꿔요)
    + [
        dish(301 + i, "side", 60 + 9 * i, 2 + i % 4, 6 + i % 5, 2 + i % 3, veg_g=80.0)
        for i in range(11)
    ]
    + [dish(401 + i, "soup", 80 + 6 * i, 5 + i % 4, 5 + i % 6, 3 + i % 4) for i in range(21)]
    + [dish(501 + i, "one_dish", 540 + 20 * i, 26 + i, 72 + 2 * i, 14 + i) for i in range(4)]
    + [dish(601 + i, "snack", 180 + 15 * i, 6 + i, 26 + i, 5 + i % 2) for i in range(4)]
    + [dish(680, "snack", 150, 22, 3, 5, tags=frozenset({"protein_boost"}), portion_max=2.0)]
    + [dish(690, "main", 240, 26, 5, 12, allergens=frozenset({"egg"}))]
)
BY_ID = {d.id: d for d in CATALOG}
START = date(2027, 1, 4)
# 위 메뉴들로 만들기 쉬운 가운데 값 (지방 60g은 7일째에 늘 12g 모자랐어요)
TARGETS = Targets(2250, 120, 255, 55)


def good_week(days=7, meals=3) -> WeekPick:
    """끼니 틀에 맞고, 같은 날 중복 없고, 한 주 횟수 제한을 지키는 답."""
    out = []
    for d in range(days):
        day_meals = []
        for s in range(meals):
            n = d * meals + s
            ids = [101 + n % 21, 201 + n % 21, 301 + n % 11, 401 + n % 21]
            if s == 0 and meals >= 3:  # 아침은 가볍게: 밥 + 국 + 반찬
                ids = [101 + n % 21, 401 + n % 21, 301 + n % 11]
            day_meals.append(MealPick(slot_index=s, dish_ids=ids))
        out.append(DayPick(date=(START + timedelta(days=d)).isoformat(), meals=day_meals))
    return WeekPick(days=out)


class FakeLLM:
    """정상 응답, 상태(거절 등), 시간 초과를 흉내 내요."""

    def __init__(self, parsed=None, status=llm_mod.OK, delay=0.0):
        self.model = "fake"
        self.parsed = parsed
        self.status = status
        self.delay = delay
        self.calls: list[tuple[str, str]] = []

    async def complete(self, system, user, schema, *, cache_system=True):
        self.calls.append((system, user))
        if self.delay:
            await asyncio.sleep(self.delay)
        parsed = self.parsed(user) if callable(self.parsed) else self.parsed
        return LLMResult(
            status=self.status,
            model=self.model,
            parsed=parsed if self.status == llm_mod.OK else None,
            input_tokens=100,
            output_tokens=50,
            cache_read_tokens=80,
            latency_ms=5,
        )


async def run(llm, allowed=None, **kw):
    allowed = allowed if allowed is not None else CATALOG
    return await plan_week_ai(
        llm,
        catalog=CATALOG,
        allowed=allowed,
        targets=TARGETS,
        meals_per_day=3,
        start_date=START,
        seed=7,
        **kw,
    )


def ai_ids(plan, di, si):
    return [i.dish.id for i in plan.days[di].meals[si].items]


async def test_valid_answer_is_used_as_is():
    pick = good_week()
    result = await run(FakeLLM(pick))
    assert result.plan.generator == "llm"
    assert result.fallback_reason is None
    assert result.plan.refilled == []
    kept = total = 0
    for d, day in enumerate(pick.days):
        got = [ai_ids(result.plan, d, m.slot_index) for m in day.meals]
        # 목표를 맞추려고 AI 메뉴를 바꾼 날은 반드시 목표에 들어야 해요. 못 맞추면 그대로 둬요.
        same = all(g[: len(m.dish_ids)] == m.dish_ids for g, m in zip(got, day.meals, strict=True))
        assert same or result.plan.days[d].within_tolerance
        kept += sum(i in g for g, m in zip(got, day.meals, strict=True) for i in m.dish_ids)
        total += sum(len(m.dish_ids) for m in day.meals)
    # 목표에 드는 날은 AI 메뉴를 그대로 두고, 메뉴를 바꿔도 못 맞춘 날만 규칙 선택기가 다시 짜요
    # (목표가 먼저, 2026-12-25). 그래서 목표를 못 맞춘 날이 거의 없어야 해요.
    assert kept / total >= 0.4, (kept, total)
    assert sum(not d.within_tolerance for d in result.plan.days) <= 1
    for day in result.plan.days:
        for meal in day.meals:
            for item in meal.items:
                assert item.dish.portion_min <= item.portion <= item.dish.portion_max


async def test_wrong_ids_are_refilled_by_rules():
    pick = good_week()
    pick.days[0].meals[0].dish_ids = [999, 201, 301]  # 없는 메뉴
    pick.days[2].meals[1].dish_ids = [108, 208]  # 끼니 틀 위반 (반찬 없음)
    result = await run(FakeLLM(pick))
    assert result.plan.generator == "llm"
    assert result.plan.refilled == [(0, 0), (2, 1)]
    reasons = {(i.date, i.slot_index): i.reason for i in result.issues}
    assert reasons[("2027-01-04", 0)] == "not_allowed"
    assert reasons[("2027-01-06", 1)] == "template"
    refilled = ai_ids(result.plan, 0, 0)
    assert 999 not in refilled and refilled
    roles = [(BY_ID[i].slot_role, BY_ID[i].tags) for i in refilled]
    assert fits_template(roles, "breakfast")  # 0번 끼니는 아침


async def test_half_invalid_meals_keep_ai_plan_and_refill():
    """절반이 걸려도 AI 식단을 버리지 않고 걸린 끼니만 다시 채워요."""
    pick = good_week(2)
    for m in pick.days[0].meals:  # 6끼 중 3끼 (50%)
        m.dish_ids = [999]
    result = await run(FakeLLM(pick), days=2)
    assert result.plan.generator == "llm"
    assert result.fallback_reason is None
    assert sorted(result.plan.refilled) == [(0, 0), (0, 1), (0, 2)]
    assert len(result.plan.days) == 2


async def test_all_invalid_meals_fall_back_to_rules():
    pick = good_week(2)
    for d in pick.days:
        for m in d.meals:
            m.dish_ids = [999]
    result = await run(FakeLLM(pick), days=2)
    assert result.plan.generator == "rules"
    assert result.fallback_reason == "too_many_invalid"
    assert len(result.plan.days) == 2


@pytest.mark.parametrize("status", ["refusal", "max_tokens", llm_mod.PARSE_ERROR, "http_500"])
async def test_failed_call_falls_back_to_rules(status):
    result = await run(FakeLLM(good_week(2), status=status), days=2)
    assert result.plan.generator == "rules"
    assert result.fallback_reason == f"llm_failed:{status}"


async def test_timeout_falls_back_to_rules():
    result = await run(FakeLLM(good_week(2), delay=1.0), timeout_s=0.05, days=2)
    assert result.plan.generator == "rules"
    assert result.fallback_reason == "llm_failed:timeout"
    assert result.call.status == llm_mod.TIMEOUT


async def test_allergen_dish_never_passes_even_if_ai_picks_it():
    allowed = filter_candidates(CATALOG, allergens=["egg"])
    pick = good_week()
    pick.days[1].meals[2].dish_ids = [106, 690, 306]  # 계란 든 메뉴
    result = await run(FakeLLM(pick), allowed=allowed, banned_allergens=("egg",))
    assert result.plan.generator == "llm"
    assert all(i.dish.id != 690 for d in result.plan.days for m in d.meals for i in m.items)
    sent = FakeLLM(pick)
    await run(sent, allowed=allowed, banned_allergens=("egg",))
    assert '"banned_dish_ids": [690]' in sent.calls[0][1]


async def test_fixed_slot_is_kept_and_ai_cannot_touch_it():
    fixed_item = PlanItem(BY_ID[501], portion=1.2, fixed=True)
    pick = good_week()
    result = await run(FakeLLM(pick), fixed={(0, 1): [fixed_item]})
    assert result.plan.generator == "llm"
    meal = result.plan.days[0].meals[1]
    assert [(i.dish.id, i.portion) for i in meal.items] == [(501, 1.2)]
    assert any(i.reason == "fixed_slot_touched" for i in result.issues)


async def test_weekly_repeat_is_replaced_with_unused_dish():
    """한 그릇 요리는 한 주 1번: 두 번째부터는 끼니를 버리지 않고 안 쓴 같은 역할 메뉴로 바꿔요."""
    pick = good_week()
    for d in range(3):
        pick.days[d].meals[0].dish_ids = [501]
    result = await run(FakeLLM(pick))
    reasons = [i.reason for i in result.issues]
    assert reasons.count("weekly_repeat_repaired") == 2
    assert "weekly_repeat" not in reasons
    assert result.plan.generator == "llm"
    count = sum(i.dish.id == 501 for d in result.plan.days for m in d.meals for i in m.items)
    assert count == 1


def test_template_and_rice_are_repaired():
    """밥 없는 끼니엔 기본 밥을 더하고, 주반찬 + 볶음밥은 기본 밥으로 바꾸고, 넘치는 반찬은 빼요."""
    rice = dish(901, "staple", 300, 6, 65, 1, tags=frozenset({"기본밥"}))
    fried = dish(902, "staple", 450, 10, 70, 12)
    pork = dish(903, "main", 300, 25, 5, 15, main_foods=("돼지고기",))
    beef = dish(904, "main", 300, 25, 5, 15, main_foods=("소고기",))
    sides = [dish(910 + i, "side", 60, 3, 6, 2, main_foods=(f"채소{i}",)) for i in range(4)]
    allowed = {d.id: d for d in (rice, fried, pork, beef, *sides)}
    slots = day_template(2)
    meals = [
        MealPick(slot_index=0, dish_ids=[903, 910]),  # 밥이 없음
        MealPick(slot_index=1, dish_ids=[902, 904, 911]),  # 주반찬 + 볶음밥
    ]
    pick = WeekPick(days=[DayPick(date=START.isoformat(), meals=meals)])
    v = validate_week(pick, dates=[START], slots=slots, allowed=allowed)
    assert not v.failed
    assert v.accepted[(0, 0)] == [rice, pork, sides[0]]
    assert v.accepted[(0, 1)] == [rice, beef, sides[1]]
    assert [i.reason for i in v.issues] == ["template_repaired", "rice_repaired"]


def test_validator_swaps_dish_outside_basket():
    """장바구니 밖 메뉴는 같은 역할의 장바구니 메뉴로 바꾸고, 카탈로그에 없는 번호는 빼요."""
    slots = day_template(3)
    basket = {d.id: d for d in CATALOG if d.id not in (205, 690)}
    catalog = {d.id: d for d in CATALOG}
    meals = [MealPick(slot_index=1, dish_ids=[101, 205, 301, 9999])]
    pick = WeekPick(days=[DayPick(date=START.isoformat(), meals=meals)])
    old = validate_week(pick, dates=[START], slots=slots, allowed=basket)
    assert (0, 1) in old.failed  # 카탈로그를 안 주면 예전처럼 걸려요
    v = validate_week(pick, dates=[START], slots=slots, allowed=basket, catalog=catalog)
    assert (0, 1) not in v.failed
    kept = [d.id for d in v.accepted[(0, 1)]]
    assert 205 not in kept and 9999 not in kept
    assert all(i in basket for i in kept)
    assert sum(BY_ID[i].slot_role == "main" for i in kept) == 1  # 주반찬은 주반찬으로
    assert "not_allowed_repaired" in [i.reason for i in v.issues]


def test_validator_trims_heavy_breakfast():
    """아침에 밥 말고 메뉴가 셋 이상이면 (끼니 틀 밖 단백질 보충 포함) 하나를 빼서 가볍게 해요."""
    slots = day_template(3)
    allowed = {d.id: d for d in CATALOG}
    meals = [MealPick(slot_index=0, dish_ids=[101, 201, 301, 680])]
    pick = WeekPick(days=[DayPick(date=START.isoformat(), meals=meals)])
    v = validate_week(pick, dates=[START], slots=slots, allowed=allowed)
    assert (0, 0) not in v.failed
    kept = v.accepted[(0, 0)]
    assert sum(d.slot_role != "staple" for d in kept) <= 2
    assert "heavy_breakfast_repaired" in [i.reason for i in v.issues]


def test_weekly_repeat_without_spare_dish_is_rejected():
    """바꿀 메뉴가 없으면 예전처럼 걸려서 규칙 선택기가 다시 채워요."""
    only = dish(950, "one_dish", 550, 30, 70, 15)
    allowed = {only.id: only}
    slots = day_template(2)
    pick = WeekPick(
        days=[
            DayPick(
                date=(START + timedelta(days=d)).isoformat(),
                meals=[MealPick(slot_index=0, dish_ids=[950])],
            )
            for d in range(2)
        ]
    )
    dates = [START, START + timedelta(days=1)]
    v = validate_week(pick, dates=dates, slots=slots, allowed=allowed)
    assert [i.reason for i in v.issues if i.reason != "missing"] == ["weekly_repeat"]


def test_validator_repairs_combo_and_fried_rice_with_main():
    """한 끼 안 어색한 조합(같은 주재료 두 개)은 곁반찬을 바꿔서, 주반찬 + 볶음밥은 기본 밥으로
    바꿔서 살려요 (기본 밥이 있을 때)."""
    rice = dish(901, "staple", 300, 6, 65, 1, tags=frozenset({"기본밥"}))
    fried = dish(902, "staple", 450, 10, 70, 12)
    tofu1 = dish(903, "main", 200, 20, 5, 10, main_foods=("두부",))
    tofu2 = dish(904, "side", 120, 10, 4, 6, main_foods=("두부",))
    spinach = dish(905, "side", 60, 3, 6, 2, main_foods=("시금치",))
    allowed = {d.id: d for d in (rice, fried, tofu1, tofu2, spinach)}
    slots = day_template(2)
    pick = WeekPick(
        days=[
            DayPick(
                date=START.isoformat(),
                meals=[
                    MealPick(slot_index=0, dish_ids=[901, 903, 904]),
                    MealPick(slot_index=1, dish_ids=[902, 903, 905]),
                ],
            )
        ]
    )
    # 같은 날 같은 메뉴(903)를 피하려고 두 번째 끼니는 날짜를 나눠 봐요.
    v1 = validate_week(pick, dates=[START], slots=slots, allowed=allowed)
    assert [i.reason for i in v1.issues][0] == "combo_repaired"
    # 두부 곁반찬(904)을 어색하지 않은 시금치(905)로 바꿔요
    assert v1.accepted[(0, 0)] == [rice, tofu1, spinach]
    pick2 = WeekPick(
        days=[
            DayPick(
                date=START.isoformat(),
                meals=[MealPick(slot_index=0, dish_ids=[902, 903, 905])],
            )
        ]
    )
    v2 = validate_week(pick2, dates=[START], slots=slots, allowed=allowed)
    # 볶음밥은 기본 밥으로 바꿔서 살려요
    assert [i.reason for i in v2.issues if i.reason != "missing"] == ["rice_repaired"]
    assert v2.accepted[(0, 0)] == [rice, tofu1, spinach]


def test_combo_without_replacement_fails():
    """어색한 메뉴를 바꿀 메뉴가 없고 빼면 끼니 틀이 깨지면 걸려요 (규칙 선택기로 다시 채움)."""
    rice = dish(911, "staple", 300, 6, 65, 1, tags=frozenset({"기본밥"}))
    tofu1 = dish(912, "main", 200, 20, 5, 10, main_foods=("두부",))
    tofu2 = dish(913, "side", 120, 10, 4, 6, main_foods=("두부",))
    allowed = {d.id: d for d in (rice, tofu1, tofu2)}
    pick = WeekPick(
        days=[
            DayPick(
                date=START.isoformat(), meals=[MealPick(slot_index=0, dish_ids=[911, 912, 913])]
            )
        ]
    )
    v = validate_week(pick, dates=[START], slots=day_template(2), allowed=allowed)
    assert (0, 0) in v.failed
    assert "combo" in [i.reason for i in v.issues]


def test_solo_meal_accepts_hearty_stew_but_not_clear_soup():
    """1인 가구 식사는 "밥 + 든든한 찌개 + 반찬"도 돼요. 맑은국 하나로는 한 끼가 안 돼요."""
    rice = dish(931, "staple", 300, 6, 65, 1, tags=frozenset({"기본밥"}))
    stew = dish(932, "soup", 300, 22, 10, 15, main_foods=("돼지고기",))
    clear = dish(933, "soup", 40, 3, 4, 1, main_foods=("콩나물",))
    side = dish(934, "side", 60, 3, 6, 2, main_foods=("시금치",))

    def check(soup):
        allowed = {d.id: d for d in (rice, soup, side)}
        meal = MealPick(slot_index=0, dish_ids=[931, soup.id, 934])
        pick = WeekPick(days=[DayPick(date=START.isoformat(), meals=[meal])])
        return validate_week(pick, dates=[START], slots=day_template(2), allowed=allowed, solo=True)

    assert check(stew).accepted[(0, 0)] == [rice, stew, side]
    assert (0, 0) in check(clear).failed


def test_day_rice_is_unified_to_most_picked():
    """하루 안의 기본 밥은 AI가 가장 많이 고른 밥으로 맞춰요."""
    white = dish(921, "staple", 300, 6, 65, 1, tags=frozenset({"기본밥"}))
    brown = dish(922, "staple", 300, 7, 63, 2, tags=frozenset({"기본밥"}))
    mains = [dish(923 + i, "main", 250, 25, 5, 10, main_foods=(f"재료{i}",)) for i in range(3)]
    sides = [dish(926 + i, "side", 60, 3, 6, 2, main_foods=(f"채소{i}",)) for i in range(2)]
    allowed = {d.id: d for d in (white, brown, *mains, *sides)}
    slots = day_template(3)
    pick = WeekPick(
        days=[
            DayPick(
                date=START.isoformat(),
                meals=[
                    MealPick(slot_index=0, dish_ids=[922, 923]),
                    MealPick(slot_index=1, dish_ids=[921, 924, 926]),
                    MealPick(slot_index=2, dish_ids=[922, 925, 927]),
                ],
            )
        ]
    )
    v = validate_week(pick, dates=[START], slots=slots, allowed=allowed)
    assert not v.failed
    staples = [d for si in range(3) for d in v.accepted[(0, si)] if d.slot_role == "staple"]
    assert staples == [brown, brown, brown]
    assert "day_rice_unified" in [i.reason for i in v.issues]


async def test_swap_note_picks_only_from_candidates():
    cands = [BY_ID[i] for i in (202, 203, 204, 205, 206)]
    llm = FakeLLM(AlternativePick(dish_ids=[204, 999, 204, 206]))
    picked, call = await pick_alternatives(llm, BY_ID[201], "덜 매운 걸로", cands)
    assert [d.id for d in picked] == [204, 206, 202]
    assert call.ok
    failed = FakeLLM(None, status="refusal")
    picked, _ = await pick_alternatives(failed, BY_ID[201], "덜 매운 걸로", cands)
    assert [d.id for d in picked] == [202, 203, 204]


def test_system_prompt_is_stable_and_has_no_user_data():
    a = build_system_prompt(CATALOG)
    b = build_system_prompt(list(reversed(CATALOG)))
    assert a == b  # 순서가 달라도 같은 글자열 → 캐시가 맞아요
    assert "2027" not in a
    assert "201|메뉴201|main|250|24|4|10|korean|main|-|-" in a  # 조리법 칸 (이름으로 모르면 역할)
    assert "적은 재료로 질리지 않는 식단" in a and "core_foods" in a


def test_core_food_menus_groups_by_food_and_style():
    """재료마다 조리법별 메뉴: 조리법이 많은 재료가 앞, 메뉴 하나뿐인 재료와 기본 밥은 빼요."""
    dishes = [
        Dish(id=1, name="닭고기 간장구이", slot_role="main", per_serving=Macros(1, 1, 1, 1),
             main_foods=("닭고기",)),
        Dish(id=2, name="닭고기 고추장볶음", slot_role="main", per_serving=Macros(1, 1, 1, 1),
             main_foods=("닭고기",)),
        Dish(id=3, name="닭가슴살 샐러드", slot_role="side", per_serving=Macros(1, 1, 1, 1),
             main_foods=("닭고기", "양배추")),
        Dish(id=4, name="양배추볶음", slot_role="side", per_serving=Macros(1, 1, 1, 1),
             main_foods=("양배추",)),
        Dish(id=5, name="가지나물", slot_role="side", per_serving=Macros(1, 1, 1, 1),
             main_foods=("가지",)),
        Dish(id=6, name="콩밥", slot_role="staple", per_serving=Macros(1, 1, 1, 1),
             main_foods=("콩",), tags=frozenset({"기본밥"})),
        Dish(id=7, name="콩자반", slot_role="side", per_serving=Macros(1, 1, 1, 1),
             main_foods=("콩",)),
    ]  # fmt: skip
    rows = core_food_menus(dishes)
    assert rows[0] == {"food": "닭고기", "menus": {"구이": [1], "볶음": [2], "생채소": [3]}}
    assert rows[1] == {"food": "양배추", "menus": {"볶음": [4], "생채소": [3]}}
    assert [r["food"] for r in rows] == ["닭고기", "양배추"]  # 가지·콩은 메뉴 하나뿐
    assert core_food_menus(list(reversed(dishes))) == rows


def test_user_message_trims_note_and_has_no_personal_info():
    req = WeekRequest(
        dates=[START],
        slots=day_template(3),
        targets=TARGETS,
        request_note="가" * 300,
    )
    msg = build_user_message(req)
    assert "가" * REQUEST_NOTE_MAX in msg and "가" * (REQUEST_NOTE_MAX + 1) not in msg
    for key in ("name", "weight", "age", "email"):
        assert f'"{key}"' not in msg


def test_user_message_lists_basket_menus_as_lines():
    """장바구니 메뉴는 번호가 아니라 카탈로그 줄로 줘서 AI가 그 안에서 고르기 쉽게 해요."""
    req = WeekRequest(dates=[START], slots=day_template(3), targets=TARGETS, basket=[BY_ID[201]])
    body = json.loads(build_user_message(req))
    assert body["basket_menus"] == [catalog_line(BY_ID[201])]
    assert "basket_dish_ids" not in body


# ── 검사기 속성 테스트 ────────────────────────────────────────────────

ids = st.sampled_from([d.id for d in CATALOG] + [999])
meal_st = st.builds(
    MealPick, slot_index=st.integers(-1, 3), dish_ids=st.lists(ids, min_size=0, max_size=6)
)
day_st = st.builds(
    DayPick,
    date=st.sampled_from([(START + timedelta(days=i)).isoformat() for i in range(8)]),
    meals=st.lists(meal_st, max_size=5),
)


@settings(max_examples=300, deadline=None)
@given(st.builds(WeekPick, days=st.lists(day_st, max_size=9)))
def test_validator_never_lets_bad_meals_through(pick):
    allowed = {d.id: d for d in filter_candidates(CATALOG, allergens=["egg"])}
    slots = day_template(3)
    dates = [START + timedelta(days=i) for i in range(7)]
    v = validate_week(pick, dates=dates, slots=slots, allowed=allowed, banned_allergens=["egg"])
    assert v.total == 21
    assert len(v.accepted) + len(v.failed) == 21
    weekly: dict[int, int] = {}
    for (di, si), dishes in v.accepted.items():
        assert 0 <= di < 7 and 0 <= si < 3
        assert all(d.id in allowed and "egg" not in d.allergens for d in dishes)
        assert fits_template([(d.slot_role, d.tags) for d in dishes], slots[si].kind)
        for d in dishes:
            weekly[d.id] = weekly.get(d.id, 0) + 1
    assert all(n <= 2 for n in weekly.values())
    for di in range(7):
        day_ids = [d.id for (dd, _), ds in v.accepted.items() if dd == di for d in ds]
        assert len(day_ids) == len(set(day_ids))


# ── 실제 SDK 응답 모양으로 상태 확인 (네트워크 없이) ─────────────────────


class _FakeMessages:
    def __init__(self, outcome):
        self.outcome = outcome
        self.kwargs = None

    async def parse(self, **kwargs):
        self.kwargs = kwargs
        if isinstance(self.outcome, Exception):
            raise self.outcome
        return self.outcome


def _response(stop_reason="end_turn", parsed=None):
    usage = SimpleNamespace(
        input_tokens=1200,
        output_tokens=300,
        cache_read_input_tokens=9000,
        cache_creation_input_tokens=0,
    )
    return SimpleNamespace(stop_reason=stop_reason, parsed_output=parsed, usage=usage)


def _llm(outcome):
    messages = _FakeMessages(outcome)
    return AnthropicLLM("claude-haiku-5-5", client=SimpleNamespace(messages=messages)), messages


async def test_anthropic_llm_ok_sends_cached_system_and_effort():
    llm, messages = _llm(_response(parsed=good_week(1)))
    result = await llm.complete("규칙", "{}", WeekPick)
    assert result.ok and result.cache_read_tokens == 9000
    assert messages.kwargs["system"][0]["cache_control"] == {"type": "ephemeral"}
    assert messages.kwargs["output_config"] == {"effort": "low"}
    assert messages.kwargs["output_format"] is WeekPick
    assert messages.kwargs["max_tokens"] == 8000


@pytest.mark.parametrize(
    ("outcome", "status"),
    [
        (_response(stop_reason="refusal"), "refusal"),
        (_response(stop_reason="max_tokens"), "max_tokens"),
        (_response(parsed=None), llm_mod.PARSE_ERROR),
        (anthropic.APITimeoutError(request=None), llm_mod.TIMEOUT),
        (anthropic.APIConnectionError(request=None), llm_mod.CONNECTION_ERROR),
    ],
)
async def test_anthropic_llm_failures_become_status(outcome, status):
    llm, _ = _llm(outcome)
    result = await llm.complete("규칙", "{}", WeekPick)
    assert result.status == status and not result.ok


async def test_llm_call_is_logged_without_text(db_session):
    from sqlalchemy import select

    from app.models import LlmCall
    from app.planner.llm_log import save_llm_call

    call = LLMResult(
        status="ok",
        model="claude-haiku-5-5",
        input_tokens=1200,
        output_tokens=300,
        cache_read_tokens=9000,
        latency_ms=2100,
    )
    row = await save_llm_call(db_session, call)
    got = (await db_session.execute(select(LlmCall).where(LlmCall.id == row.id))).scalar_one()
    assert (got.model, got.cache_read_tokens, got.status) == ("claude-haiku-5-5", 9000, "ok")


def test_validator_keeps_lunchbox_lunch():
    """도시락이면 AI가 고른 점심의 싸기 어려운 메뉴(팔보채 등)를 같은 역할의 다른 메뉴로 바꿔요."""
    rice = dish(901, "staple", 300, 6, 65, 1, tags=frozenset({"기본밥"}))
    saucy = dish(903, "main", 300, 25, 5, 15, main_foods=("해물",), lunchbox_ok=False)
    pork = dish(904, "main", 300, 25, 5, 15, main_foods=("돼지고기",))
    beef = dish(905, "main", 300, 25, 5, 15, main_foods=("소고기",))
    sides = [dish(910 + i, "side", 60, 3, 6, 2, main_foods=(f"채소{i}",)) for i in range(2)]
    allowed = {d.id: d for d in (rice, saucy, pork, beef, *sides)}
    meals = [
        MealPick(slot_index=0, dish_ids=[901, 903, 910]),
        MealPick(slot_index=1, dish_ids=[901, 905, 911]),
    ]
    pick = WeekPick(days=[DayPick(date=START.isoformat(), meals=meals)])
    slots = day_template(2)
    v = validate_week(pick, dates=[START], slots=slots, allowed=allowed, lunchbox=True)
    assert not v.failed
    assert saucy not in v.accepted[(0, 0)]
    assert "meal_fit_repaired" in [i.reason for i in v.issues]
    # 도시락이 아니면 그대로 둬요
    v2 = validate_week(pick, dates=[START], slots=slots, allowed=allowed)
    assert saucy in v2.accepted[(0, 0)]
