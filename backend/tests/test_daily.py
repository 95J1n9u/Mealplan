"""미리 정한 3일 식단: 먹고 기록 끼니 비우기, 단백질 권고."""

from datetime import date

from app.planner.daily import (
    LOG_PROTEIN_RATIO,
    PLANNED_PROTEIN_MAX,
    expected_log_macros,
    is_log_item,
    log_fixed,
    planning_logs,
    protein_advice,
    strip_log_items,
)
from app.planner.types import Macros, Targets
from app.planner.week import plan_days
from tests.test_planner import CATALOG

TARGET = Targets(1800, 90, 220, 55)


def test_expected_log_macros_default_learned_and_skip():
    base = expected_log_macros(TARGET, 0.22)
    assert round(base.kcal) == round(1800 * 0.22)
    assert abs(base.protein - 90 * 0.22) < 1e-6
    assert abs(planning_logs(TARGET, {0: base})[0].protein - 90 * 0.22 * LOG_PROTEIN_RATIO) < 1e-6
    assert expected_log_macros(TARGET, 0.22, skips_meal=True) == Macros()
    # 기록이 적으면 비율, 충분하면 평균 (안 먹은 날 0 포함)
    few = [Macros(600, 10, 80, 20)] * 2
    assert expected_log_macros(TARGET, 0.22, few) == base
    learned = expected_log_macros(TARGET, 0.22, [Macros(300, 10, 40, 10)] * 2 + [Macros()])
    assert round(learned.kcal) == 200
    # 너무 큰 기록은 묶어요
    big = expected_log_macros(TARGET, 0.22, [Macros(3000, 30, 300, 100)] * 3)
    assert big.kcal <= 1800 * 0.22 * 1.6 + 1e-6


def test_log_slot_is_not_planned_and_stripped():
    breakfast = planning_logs(TARGET, {0: expected_log_macros(TARGET, 0.22)})[0]
    fixed = log_fixed(3, {0: ("아침", breakfast)})
    week = plan_days(CATALOG, TARGET, 3, date(2027, 1, 4), seed=7, days=3, fixed=fixed)
    for day in week.days:
        assert all(is_log_item(i) for i in day.meals[0].items)
        assert day.meals[1].items and day.meals[2].items
        planned = sum((i.macros for m in day.meals[1:] for i in m.items), Macros())
        if day.within_tolerance:  # 짜 준 끼니가 단백질 여유를 둬요
            assert planned.protein + breakfast.protein >= TARGET.protein - 1e-6
        strip_log_items(day)
        assert day.meals[0].items == [] and day.meals[0].state == "log"


def test_dinner_only_plan_is_not_overloaded():
    """저녁만 짜면 저녁이 제 몫보다 훨씬 많은 단백질을 떠맡지 않아요 (2027-01-01)."""
    logs = {0: expected_log_macros(TARGET, 0.22), 1: expected_log_macros(TARGET, 0.41)}
    planned = planning_logs(TARGET, logs)
    dinner = TARGET.protein - sum(m.protein for m in planned.values())
    assert abs(dinner - TARGET.protein * 0.37 * PLANNED_PROTEIN_MAX) < 1e-6
    assert [m.kcal for m in planned.values()] == [m.kcal for m in logs.values()]
    assert planning_logs(TARGET, {0: Macros()}) == {0: Macros()}


def test_protein_advice():
    assert protein_advice(120, Macros(1800, 115, 0, 0)) is None
    tip = protein_advice(120, Macros(1800, 96, 0, 0))
    assert tip is not None and tip.short_g == 25
    assert "25g" in tip.message and "프로틴 음료" in tip.message
