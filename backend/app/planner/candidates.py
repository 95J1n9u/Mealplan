"""후보 거르기: 알레르기·싫어하는 재료·메뉴 분류로 메뉴를 빼요.

알레르기와 싫어하는 재료는 메뉴의 모든 재료(영양 계산에서 뺀 국물 재료 포함)로 확인해요.
"""

from collections import defaultdict
from collections.abc import Iterable

from app.planner.types import Dish


def filter_candidates(
    dishes: Iterable[Dish],
    *,
    allergens: Iterable[str] = (),
    dislike_food_ids: Iterable[int] = (),
    cuisines: Iterable[str] = (),
) -> list[Dish]:
    banned_codes = set(allergens)
    banned_foods = set(dislike_food_ids)
    wanted_cuisines = set(cuisines)
    return [
        d
        for d in dishes
        if not (d.allergens & banned_codes)
        and not (d.food_ids & banned_foods)
        and (not wanted_cuisines or d.cuisine in wanted_cuisines)
    ]


def by_role(dishes: Iterable[Dish]) -> dict[str, list[Dish]]:
    out: dict[str, list[Dish]] = defaultdict(list)
    for d in dishes:
        out[d.slot_role].append(d)
    return dict(out)
