"""주간 리포트와 코치 한마디 (구독). AI 없이 기록으로 계산해요 (개인 정보를 밖으로 보내지 않아요).

기록한 끼니와 식단에 없는 음식만 세요. 체크하지 않은 끼니는 먹은 걸로 치지 않아요 (2026-12-30).
기록을 빠뜨린 날까지 평균에 넣으면 실제보다 적게 나와요.
그래서 하루 평균과 한마디는 끼니를 다 기록한 날로만 내요.
"""

from dataclasses import dataclass, field
from datetime import date

from app.planner.daily import ADVICE_MIN_SHORT_G
from app.planner.types import Macros

PROTEIN_OK_RATIO = 0.95
KCAL_OVER_RATIO = 1.1
KCAL_UNDER_RATIO = 0.85
# 직접 기록한 끼니가 이 비율보다 적으면 잘했다·모자랐다고 말하지 않아요
MIN_RECORDED_RATIO = 0.5


@dataclass
class DayRecord:
    date: date
    eaten: Macros  # 기록한 끼니 + 식단에 없는 음식
    target: Macros
    meals: int
    recorded: int  # 먹었어요·안 먹었어요·다르게 먹었어요로 직접 기록한 끼니
    skipped: int
    skipped_labels: list[str] = field(default_factory=list)

    @property
    def complete(self) -> bool:
        return self.meals > 0 and self.recorded == self.meals


@dataclass
class WeeklyReport:
    days: int
    recorded_days: int
    protein_days: int
    avg_kcal: float
    avg_protein: float
    target_kcal: float
    target_protein: float
    skipped_meals: int
    tips: list[str]
    # 직접 기록한 끼니와 전체 끼니
    recorded_meals: int = 0
    total_meals: int = 0


def weekly_report(days: list[DayRecord]) -> WeeklyReport:
    n = len(days)
    if n == 0:
        return WeeklyReport(
            0, 0, 0, 0, 0, 0, 0, 0, ["식단을 만들고 하루가 지나면 리포트가 생겨요."]
        )
    full = [d for d in days if d.complete]
    kcal = sum(d.eaten.kcal for d in full) / len(full) if full else 0.0
    protein = sum(d.eaten.protein for d in full) / len(full) if full else 0.0
    base = full or days
    t_kcal = sum(d.target.kcal for d in base) / len(base)
    t_protein = sum(d.target.protein for d in base) / len(base)
    skipped = sum(d.skipped for d in days)
    return WeeklyReport(
        days=n,
        recorded_days=len(full),
        protein_days=sum(1 for d in days if _protein_ok(d)),
        avg_kcal=round(kcal),
        avg_protein=round(protein, 1),
        target_kcal=round(t_kcal),
        target_protein=round(t_protein, 1),
        skipped_meals=skipped,
        tips=coach_tips(days, kcal, protein, t_kcal, t_protein),
        recorded_meals=sum(d.recorded for d in days),
        total_meals=sum(d.meals for d in days),
    )


def _protein_ok(d: DayRecord) -> bool:
    return d.eaten.protein >= d.target.protein * PROTEIN_OK_RATIO


def coach_tips(
    days: list[DayRecord],
    kcal: float,
    protein: float,
    t_kcal: float,
    t_protein: float,
) -> list[str]:
    """코치 한마디: 가장 도움이 될 것부터 최대 3개.

    kcal·protein은 끼니를 다 기록한 날의 평균이에요. 기록이 적거나 다 기록한 날이 없으면
    잘했다·모자랐다고 말하지 않아요.
    """
    tips: list[str] = []
    recorded = sum(d.recorded for d in days)
    if recorded < sum(d.meals for d in days) * MIN_RECORDED_RATIO:
        tips.append(
            "아직 기록이 없어요. 끼니 알림에서 [먹었어요]만 눌러도 진짜 먹은 대로 보여 드려요."
            if recorded == 0
            else "아직 기록이 적어요. 절반 넘게 기록하면 잘한 점과 모자란 점을 알려 드려요."
        )
        return tips + _skip_tips(days)
    full = [d for d in days if d.complete]
    if not full:
        tips.append("하루 끼니를 다 기록하면 잘한 점과 모자란 점을 알려 드려요.")
        return tips + _skip_tips(days)
    short = t_protein - protein
    if short >= ADVICE_MIN_SHORT_G:
        tips.append(
            f"단백질이 하루 평균 {round(short)}g 모자랐어요. "
            "간식으로 프로틴 음료나 삶은 달걀을 더해 보세요."
        )
    elif all(_protein_ok(d) for d in full):
        tips.append("다 기록한 날은 모두 단백질 목표를 채웠어요. 지금처럼만 이어 가요.")
    if kcal > t_kcal * KCAL_OVER_RATIO:
        tips.append("열량이 목표보다 많았어요. 먹고 기록하는 끼니를 조금 가볍게 해 보세요.")
    elif kcal < t_kcal * KCAL_UNDER_RATIO:
        tips.append("열량이 목표보다 적었어요. 거른 끼니가 있으면 간단히라도 챙겨 드세요.")
    tips += _skip_tips(days)
    if not tips:
        tips.append("목표에 잘 맞게 먹었어요. 다음 식단도 같은 흐름으로 가요.")
    return tips[:3]


def _skip_tips(days: list[DayRecord]) -> list[str]:
    """자주 거른 끼니가 있으면 "먹고 기록"으로 바꾸기를 권해요."""
    skipped: dict[str, int] = {}
    for d in days:
        for label in d.skipped_labels:
            skipped[label] = skipped.get(label, 0) + 1
    if not skipped:
        return []
    label, count = max(skipped.items(), key=lambda kv: kv[1])
    if count < 2:
        return []
    return [
        f"{label}을 {count}번 걸렀어요. 자주 거르면 식단 만들 때 "
        f"{label}을 '먹고 기록'으로 바꿔 보세요. 재료가 덜 남아요."
    ]
