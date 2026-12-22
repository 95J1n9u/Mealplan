"""후보 거르기: 알레르기·싫어하는 재료·메뉴 분류·만들기 난이도·낯선 메뉴로 메뉴를 빼요.

알레르기와 싫어하는 재료는 메뉴의 모든 재료(영양 계산에서 뺀 국물 재료 포함)로 확인해요.
"""

from collections import defaultdict
from collections.abc import Callable, Iterable

from app.cook_effort import EASY
from app.planner.types import Dish

# 어려운 메뉴·낯선 메뉴를 뺄 때, 역할마다 남는 메뉴가 이보다 적으면 그 역할은 그대로 둬요.
# (알레르기·분류로 많이 걸러진 사용자도 식단이 나오게)
MIN_KEPT_PER_ROLE = 4


def filter_candidates(
    dishes: Iterable[Dish],
    *,
    allergens: Iterable[str] = (),
    dislike_food_ids: Iterable[int] = (),
    cuisines: Iterable[str] = (),
    easy_only: bool = False,
    familiar_only: bool = False,
) -> list[Dish]:
    """알레르기·싫어하는 재료·분류로 거른 뒤, 옵션에 따라 더 빼요.

    easy_only: 쉬운 요리만 남겨요. 어려운 메뉴(튀김, 베이킹 등)도, 보통 메뉴(해물 손질, 통생선
    굽기, 부치기 등)도 빼요. 예전에는 어려운 메뉴만 빼고 보통 메뉴는 가중치만 낮춰서 "쉬운 요리"
    식단에 가자미구이·팔보채가 나왔어요 (2026-12-22).
    familiar_only: 낯선 메뉴(요리 대회 레시피 같은 창작 요리)를 빼요.
    """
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
    # 생선·오징어를 반 마리만 쓰고 남기는 메뉴는 빼요
    out = drop_where(out, lambda d: d.piece_leftover)
    if familiar_only:
        out = drop_where(out, lambda d: d.unusual)
    if easy_only:
        out = drop_where(out, lambda d: d.effort > EASY)
    return out


def drop_where(dishes: list[Dish], drop: Callable[[Dish], bool]) -> list[Dish]:
    """drop에 걸리는 메뉴를 빼요. 역할마다 남는 메뉴가 너무 적으면 그 역할은 그대로 둬요."""
    kept: dict[str, int] = defaultdict(int)
    for d in dishes:
        if not drop(d):
            kept[d.slot_role] += 1
    return [d for d in dishes if not drop(d) or kept[d.slot_role] < MIN_KEPT_PER_ROLE]


def by_role(dishes: Iterable[Dish]) -> dict[str, list[Dish]]:
    out: dict[str, list[Dish]] = defaultdict(list)
    for d in dishes:
        out[d.slot_role].append(d)
    return dict(out)
