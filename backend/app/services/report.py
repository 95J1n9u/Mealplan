"""주간 리포트와 코치 한마디 (구독). AI 없이 기록으로 계산해요 (개인 정보를 밖으로 보내지 않아요).

기록하지 않은 끼니는 먹은 걸로 쳐요. "먹고 기록" 끼니를 기록하지 않았으면 그 끼니 몫(예상)으로 쳐요.
"""

from dataclasses import dataclass, field
from datetime import date

from app.planner.daily import ADVICE_MIN_SHORT_G
from app.planner.types import Macros

PROTEIN_OK_RATIO = 0.95
KCAL_OVER_RATIO = 1.1
KCAL_UNDER_RATIO = 0.85


@dataclass
class DayRecord:
    date: date
    eaten: Macros
    target: Macros
    meals: int
    recorded: int  # 먹었어요·안 먹었어요·다르게 먹었어요로 직접 기록한 끼니
    skipped: int
    skipped_labels: list[str] = field(default_factory=list)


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


def weekly_report(days: list[DayRecord]) -> WeeklyReport:
    n = len(days)
    if n == 0:
        return WeeklyReport(0, 0, 0, 0, 0, 0, 0, 0, ["이번 주 식단을 만들면 리포트가 생겨요."])
    kcal = sum(d.eaten.kcal for d in days) / n
    protein = sum(d.eaten.protein for d in days) / n
    t_kcal = sum(d.target.kcal for d in days) / n
    t_protein = sum(d.target.protein for d in days) / n
    protein_days = sum(
        1 for d in days if d.eaten.protein >= d.target.protein * PROTEIN_OK_RATIO
    )
    recorded_days = sum(1 for d in days if d.recorded == d.meals and d.meals > 0)
    skipped = sum(d.skipped for d in days)
    return WeeklyReport(
        days=n,
        recorded_days=recorded_days,
        protein_days=protein_days,
        avg_kcal=round(kcal),
        avg_protein=round(protein, 1),
        target_kcal=round(t_kcal),
        target_protein=round(t_protein, 1),
        skipped_meals=skipped,
        tips=coach_tips(days, kcal, protein, t_kcal, t_protein, protein_days),
    )


def coach_tips(
    days: list[DayRecord],
    kcal: float,
    protein: float,
    t_kcal: float,
    t_protein: float,
    protein_days: int,
) -> list[str]:
    """코치 한마디: 가장 도움이 될 것부터 최대 3개."""
    tips: list[str] = []
    short = t_protein - protein
    if short >= ADVICE_MIN_SHORT_G:
        tips.append(
            f"단백질이 하루 평균 {round(short)}g 모자랐어요. "
            "간식으로 프로틴 음료나 삶은 달걀을 더해 보세요."
        )
    elif protein_days == len(days):
        tips.append("단백질 목표를 매일 채웠어요. 지금처럼만 이어 가요.")
    if kcal > t_kcal * KCAL_OVER_RATIO:
        tips.append("열량이 목표보다 많았어요. 먹고 기록하는 끼니를 조금 가볍게 해 보세요.")
    elif kcal < t_kcal * KCAL_UNDER_RATIO:
        tips.append("열량이 목표보다 적었어요. 거른 끼니가 있으면 간단히라도 챙겨 드세요.")
    skipped: dict[str, int] = {}
    for d in days:
        for label in d.skipped_labels:
            skipped[label] = skipped.get(label, 0) + 1
    if skipped:
        label, count = max(skipped.items(), key=lambda kv: kv[1])
        if count >= 2:
            tips.append(
                f"{label}을 {count}번 걸렀어요. 자주 거르면 식단 만들 때 "
                f"{label}을 '먹고 기록'으로 바꿔 보세요. 재료가 덜 남아요."
            )
    unrecorded = sum(1 for d in days if d.recorded == 0)
    if unrecorded >= 3:
        tips.append(
            "기록하지 않은 날은 먹은 걸로 쳐요. 알림 버튼으로 한 번만 눌러 주면 더 정확해져요."
        )
    if not tips:
        tips.append("목표에 잘 맞게 먹었어요. 다음 3일도 같은 흐름으로 가요.")
    return tips[:3]
