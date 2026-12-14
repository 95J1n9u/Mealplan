"""메뉴 검수 기준 (명세서: 식약처 데이터 가져오기와 매핑 > 검수 기준).

reviewed로 바꾸기 전에 check_dish()가 빈 목록을 돌려줘야 해요.
"""

from dataclasses import dataclass

from app.models.food import SLOT_ROLES
from app.nutrition import kcal_diff_pct

KCAL_TOLERANCE_PCT = 25.0
SERVING_G_RANGE = (30.0, 1500.0)
PORTION_RANGE = (0.1, 3.0)


@dataclass
class DishReviewInput:
    slot_role: str | None
    serving_g: float | None
    portion_min: float | None
    portion_max: float | None
    kcal: float | None
    ref_kcal: float | None
    review_note: str | None
    ingredient_count: int
    unmatched_parts: list[str]
    missing_nutrient_foods: int


def check_dish(d: DishReviewInput) -> list[str]:
    """검수 기준을 못 넘은 이유 목록. 비어 있으면 reviewed가 될 수 있어요."""
    problems: list[str] = []
    if d.slot_role not in SLOT_ROLES:
        problems.append("slot_role 없음")
    if d.ingredient_count == 0:
        problems.append("재료 없음")
    if d.unmatched_parts:
        problems.append(f"foods와 연결 안 된 재료 {len(d.unmatched_parts)}개")
    if d.missing_nutrient_foods:
        problems.append(f"영양값이 비어 있는 재료 {d.missing_nutrient_foods}개")
    lo, hi = SERVING_G_RANGE
    if d.serving_g is None or not lo <= d.serving_g <= hi:
        problems.append(f"1인분 g이 {lo:.0f}~{hi:.0f} 밖")
    pmin, pmax = PORTION_RANGE
    if d.portion_min is None or d.portion_max is None:
        problems.append("portion_min·portion_max 없음")
    elif not pmin <= d.portion_min <= 1.0 <= d.portion_max <= pmax:
        problems.append(f"portion 범위는 {pmin} ≤ min ≤ 1 ≤ max ≤ {pmax}")
    if d.kcal is None or d.kcal <= 0:
        problems.append("계산 열량 없음")
    diff = kcal_diff_pct(d.kcal, d.ref_kcal)
    if diff is not None and abs(diff) > KCAL_TOLERANCE_PCT and not (d.review_note or "").strip():
        problems.append(f"식약처 열량과 {diff:+.0f}% 차이: 사유 메모(review_note) 필요")
    return problems
