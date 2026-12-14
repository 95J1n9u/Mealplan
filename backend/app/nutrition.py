"""영양 계산. 숫자의 기준은 언제나 foods(100g당)예요 (CLAUDE.md 규칙 1)."""

from collections.abc import Iterable
from dataclasses import dataclass, field


@dataclass(frozen=True)
class FoodPer100:
    food_id: int
    kcal: float | None
    protein: float | None
    carb: float | None
    fat: float | None


@dataclass
class NutritionTotals:
    kcal: float = 0.0
    protein_g: float = 0.0
    carb_g: float = 0.0
    fat_g: float = 0.0
    grams: float = 0.0
    # 영양값이 비어(NULL) 있어 0으로 계산된 재료
    missing_food_ids: set[int] = field(default_factory=set)

    def rounded(self) -> "NutritionTotals":
        return NutritionTotals(
            kcal=round(self.kcal, 1),
            protein_g=round(self.protein_g, 1),
            carb_g=round(self.carb_g, 1),
            fat_g=round(self.fat_g, 1),
            grams=round(self.grams, 1),
            missing_food_ids=set(self.missing_food_ids),
        )


def sum_ingredients(items: Iterable[tuple[FoodPer100, float]]) -> NutritionTotals:
    """(재료 100g당 영양, 그램) 목록을 더해요."""
    totals = NutritionTotals()
    for food, grams in items:
        ratio = grams / 100.0
        values = (food.kcal, food.protein, food.carb, food.fat)
        if any(v is None for v in values):
            totals.missing_food_ids.add(food.food_id)
        totals.kcal += (food.kcal or 0.0) * ratio
        totals.protein_g += (food.protein or 0.0) * ratio
        totals.carb_g += (food.carb or 0.0) * ratio
        totals.fat_g += (food.fat or 0.0) * ratio
        totals.grams += grams
    return totals.rounded()


def kcal_diff_pct(calc: float | None, ref: float | None) -> float | None:
    """다시 계산한 열량과 식약처 값의 차이(%). 비교할 수 없으면 None."""
    if calc is None or not ref:
        return None
    return round((calc - ref) / ref * 100.0, 1)
