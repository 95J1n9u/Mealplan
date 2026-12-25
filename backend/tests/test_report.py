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
    good = weekly_report([day(TARGET, 3), day(TARGET, 2)])
    assert good.tips == ["단백질 목표를 매일 채웠어요. 지금처럼만 이어 가요."]
    low = weekly_report([day(Macros(1500, 60, 200, 40), 3, ("점심",))] * 2)
    assert "단백질이 하루 평균 40g 모자랐어요" in low.tips[0]
    assert any("점심을 2번 걸렀어요" in t for t in low.tips)


def test_skip_tip_shows_even_with_few_records():
    r = weekly_report([day(TARGET, 1, ("아침",))] * 3)
    assert "아직 기록이 적어요" in r.tips[0]
    assert any("아침을 3번 걸렀어요" in t for t in r.tips)
