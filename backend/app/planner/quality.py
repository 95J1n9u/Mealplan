"""하루 식단의 흠 점수: 목표를 맞춘 답이 여럿일 때 어느 하루가 더 먹기 좋은지 견줘요.

최적화는 뽑힌 후보 몇 개 안에서만 고르니, 목표를 맞춘 첫 답에도 반찬 네 가지·채소 없는 끼니·
점심과 저녁의 같은 재료가 남아 있었어요 (3일 식단 16개에서 흠 없는 날이 46%, 2026-12-25).
흠이 있으면 후보를 다시 뽑아 보고, 가장 흠이 적은 하루를 써요 (week.build_day, ai_week).
"""

from collections import Counter
from itertools import combinations

from app.planner.combo import (
    ONE_PER_MEAL_FAMILIES,
    day_clash,
    day_same_family,
    day_same_food,
    day_same_side_protein,
    feature_foods,
    protein_family,
)
from app.planner.rule_picker import RulePicker
from app.planner.templates import BREAKFAST_LABEL, PLAIN_RICE_TAG, PROTEIN_BOOST_TAG
from app.planner.types import PlanDay, PlanMeal

# 점심·저녁에 밥 말고 아무 메뉴도 없는 끼니
EMPTY_MEAL = 10.0
# 점심·저녁에 채소가 이만큼(g)도 없는 끼니
LOW_VEG_G = 40.0
NO_VEG = 1.5
# 한 끼 메뉴(밥 빼고)가 PlanMeal.max_dishes를 넘은 하나마다 (만들기 번거로워요)
MANY_DISHES = 1.0
# 점심·저녁이 같은 고기·생선이거나, 재료와 조리법이 같은 메뉴
SAME_DISH = 2.0
# 점심·저녁에 달걀(또는 두부) 메뉴가 또
SAME_SIDE_PROTEIN = 1.0
# 같은 재료를 다른 요리로 (괜찮지만, 비슷한 답이면 안 겹치는 쪽)
SHARED_FOOD = 0.5
# 이번 식단에 질릴 만큼(combo.food_uses_free) 나온 주재료 하나마다
FOOD_OVER = 1.0
# 앞 식단이나 이번 식단에 이미 나온 메뉴 하나마다 (쉬는 규칙이 없는 구운 두부·삶은 달걀 같은
# 단백질 보충 메뉴가 식단마다 나왔어요)
EATEN_AGAIN = 0.5
# 이번 식단에 이미 나온 주반찬·한 그릇 요리를 또
SAME_MAIN_AGAIN = 2.0
# 이만큼까지는 괜찮은 하루로 봐요 (같은 재료를 다른 요리로 쓴 것 하나)
OK_FLAWS = SHARED_FOOD


def day_flaws(picker: RulePicker, day: PlanDay) -> float:
    """작을수록 좋아요. 0이면 흠이 없어요. picker에는 이날 메뉴를 아직 세지 않은 상태여야 해요."""
    ours = [m for m in day.meals if _ours(m)]
    meals = [[i.dish for i in m.items if PLAIN_RICE_TAG not in i.dish.tags] for m in ours]
    score = 0.0
    for meal, dishes in zip(ours, meals, strict=True):
        if not dishes:
            score += EMPTY_MEAL
            continue
        score += NO_VEG * (sum(d.veg_g for d in dishes) < LOW_VEG_G)
        score += MANY_DISHES * max(0, len(dishes) - meal.max_dishes)
    for m1, m2 in combinations(meals, 2):
        pairs = [(a, b) for a in m1 for b in m2]
        if _meats(m1) & _meats(m2) or any(
            day_clash(a, b) or day_same_family(a, b) or day_same_food(a, b) for a, b in pairs
        ):
            score += SAME_DISH
        elif any(feature_foods(a) & feature_foods(b) for a, b in pairs):
            score += SHARED_FOOD
        score += SAME_SIDE_PROTEIN * any(day_same_side_protein(a, b) for a, b in pairs)
    score += EATEN_AGAIN * sum(
        d.id in picker.recent or picker.week_counts[d.id] > 0 for dishes in meals for d in dishes
    )
    score += SAME_MAIN_AGAIN * sum(
        d.slot_role in ("main", "one_dish") and picker.week_counts[d.id] > 0
        for dishes in meals
        for d in dishes
    )
    today = Counter(f for dishes in meals for d in dishes for f in feature_foods(d))
    score += FOOD_OVER * sum(1 for f in today if picker.uses_over(f, today[f]) > 0)
    return score


def _meats(dishes) -> set[str]:
    """끼니의 고기·생선 종류. 단백질 보충 메뉴(닭가슴살 구이 등)도 세요.

    최적화 조건은 목표 때문에 빼 줘서, 점심 닭가슴살 스테이크 + 저녁 닭가슴살 구이가 나왔어요.
    """
    return {
        f
        for d in dishes
        if (d.slot_role in ("main", "one_dish") or PROTEIN_BOOST_TAG in d.tags)
        and (f := protein_family(d)) is not None
        and f not in ONE_PER_MEAL_FAMILIES
    }


def _ours(meal: PlanMeal) -> bool:
    """우리가 고르는 점심·저녁 (고정한 끼니, 먹고 기록 끼니는 빼요)."""
    if meal.label == BREAKFAST_LABEL or meal.label.endswith("간식"):
        return False
    return not any(i.fixed for i in meal.items)
