"""주간 리포트: 기록이 적으면 잘했다·모자랐다고 말하지 않아요."""

from datetime import date

from app.planner.types import Macros
from app.services.report import DayRecord, weekly_report

TARGET = Macros(2000, 100, 250, 60)


def day(eaten: Macros, recorded: int, skipped: tuple[str, ...] = ()) -> DayRecord:
    return DayRecord(date(2026, 12, 24), eaten, TARGET, 3, recorded, len(skipped), list(skipped))


def test_no_praise_without_records():
    r = weekly_report([day(TARGET, 0)] * 2)
    assert (r.recorded_meals, r.total_meals) == (0, 6)
    assert len(r.tips) == 1 and "아직 기록이 없어요" in r.tips[0]
    few = weekly_report([day(Macros(1000, 40, 100, 30), 1)])
    assert "아직 기록이 적어요" in few.tips[0]


def test_tips_when_recorded_enough():
    # 평균과 한마디는 끼니를 다 기록한 날로만 내요 (빠뜨린 날이 평균을 낮추지 않게)
    good = weekly_report([day(TARGET, 3), day(Macros(1200, 55, 150, 40), 2)])
    assert good.tips == ["다 기록한 날은 모두 단백질 목표를 채웠어요. 지금처럼만 이어 가요."]
    assert (good.avg_kcal, good.recorded_days, good.protein_days, good.days) == (2000, 1, 1, 2)
    low = weekly_report([day(Macros(1500, 60, 200, 40), 3, ("점심",))] * 2)
    assert "단백질이 하루 평균 40g 모자랐어요" in low.tips[0]
    assert any("점심을 2번 걸렀어요" in t for t in low.tips)


def test_no_average_without_a_complete_day():
    r = weekly_report([day(Macros(1200, 55, 150, 40), 2)] * 3)
    assert (r.avg_kcal, r.recorded_days, r.target_kcal) == (0, 0, 2000)
    assert r.tips == ["하루 끼니를 다 기록하면 잘한 점과 모자란 점을 알려 드려요."]


def test_skip_tip_shows_even_with_few_records():
    r = weekly_report([day(TARGET, 1, ("아침",))] * 3)
    assert "아직 기록이 적어요" in r.tips[0]
    assert any("아침을 3번 걸렀어요" in t for t in r.tips)
