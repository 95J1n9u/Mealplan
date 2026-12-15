"""후보 거르기: 알레르기·싫어하는 재료·메뉴 분류·만들기 난이도로 메뉴를 빼요.

알레르기와 싫어하는 재료는 메뉴의 모든 재료(영양 계산에서 뺀 국물 재료 포함)로 확인해요.
"""

from collections import defaultdict
from collections.abc import Iterable

from app.cook_effort import HARD
from app.planner.types import Dish

# 쉬운 요리 위주일 때, 역할마다 어렵지 않은 메뉴가 이보다 적으면 그 역할은 어려운 메뉴도 남겨요.
# (알레르기·분류로 많이 걸러진 사용자도 식단이 나오게)
MIN_NOT_HARD_PER_ROLE = 4


def filter_candidates(
    dishes: Iterable[Dish],
    *,
    allergens: Iterable[str] = (),
    dislike_food_ids: Iterable[int] = (),
    cuisines: Iterable[str] = (),
    easy_only: bool = False,
) -> list[Dish]:
    """easy_only면 어려운 메뉴(튀김, 베이킹, 김치 담그기 등)를 빼요. 알레르기는 늘 먼저 걸러요."""
    banned_codes = set(allergens)
    banned_foods = set(dislike_food_ids)
    wanted_cuisines = set(cuisines)
    out = [
        d
        for d in dishes
        if not (d.allergens & banned_codes)
        and not (d.food_ids & banned_foods)
        and (not wanted_cuisines or d.cuisine in wanted_cuisines)
    ]
    if easy_only:
        out = drop_hard(out)
    return out


def drop_hard(dishes: list[Dish]) -> list[Dish]:
    """어려운 메뉴를 빼요. 역할마다 남는 메뉴가 너무 적으면 그 역할은 그대로 둬요."""
    not_hard: dict[str, int] = defaultdict(int)
    for d in dishes:
        if d.effort < HARD:
            not_hard[d.slot_role] += 1
    return [d for d in dishes if d.effort < HARD or not_hard[d.slot_role] < MIN_NOT_HARD_PER_ROLE]


def by_role(dishes: Iterable[Dish]) -> dict[str, list[Dish]]:
    out: dict[str, list[Dish]] = defaultdict(list)
    for d in dishes:
        out[d.slot_role].append(d)
    return dict(out)
