"""후보 거르기: 알레르기·싫어하는 재료·메뉴 분류·만들기 난이도·낯선 메뉴로 메뉴를 빼요.

알레르기와 싫어하는 재료는 메뉴의 모든 재료(영양 계산에서 뺀 국물 재료 포함)로 확인해요.
"""

from collections import defaultdict
from collections.abc import Callable, Iterable, Mapping
from datetime import date

from app.cook_effort import EASY
from app.planner.templates import PLAIN_RICE_TAG, PROTEIN_BOOST_TAG
from app.planner.types import Dish, is_stew

# 어려운 메뉴·낯선 메뉴를 뺄 때, 역할마다 남는 메뉴가 이보다 적으면 그 역할은 그대로 둬요.
# (알레르기·분류로 많이 걸러진 사용자도 식단이 나오게)
MIN_KEPT_PER_ROLE = 4
# 먹은 메뉴를 쉬게 하는 날 수 (역할별). 이 안에 먹은 메뉴는 다음 식단 후보에서 빼요.
# 가중치로만 낮출 때는 남은 재료 보너스가 더 커서 7일 안에 같은 메인이 한 달에 22번 나왔어요.
# 남은 재료는 그대로 이어 쓰되 다른 요리로 쓰게 해요 (2026-12-24).
# 간식은 쉬게 하지 않아요: 단백질을 채우는 간식이 몇 가지뿐이라, 쉬게 하면 단백질 목표가 높은
# 식단은 열량이 넘쳤어요 (30일 중 16일).
# 메인은 메뉴가 1,510개(쉬운 요리 956개)로 늘어서 7일 → 14일로 늘렸어요: 한 달에 나오는 메인이
# 48 → 55가지, 장보기 줄 수와 목표 달성은 그대로 (2026-12-24).
# 반찬·국은 3일 → 7일로 늘렸어요: 3일이면 단백질이 많은 멸치볶음·황태채볶음이 식단마다 돌아왔어요.
# 쉬운 반찬만 240가지라 목표 달성은 그대로고, 보름에 나오는 메뉴가 늘었어요 (2026-12-25).
REST_DAYS = {"main": 14, "one_dish": 14, "side": 7, "soup": 7}
# 단백질을 채우려고 점심·저녁에 얹는 간식(구운 두부, 삶은 달걀)은 바로 앞 식단에 나왔으면 쉬어요:
# "구운 두부와 간장"이 식단마다 나왔어요. 이제 두부·달걀·멸치 반찬도 단백질을 채워 줘요 (2026-12-25)
BOOST_REST_DAYS = 3
# 쉬게 한 뒤 역할마다 이만큼은 남아야 해요 (알레르기 등으로 후보가 적으면 그 역할은 쉬지 않아요)
MIN_KEPT_AFTER_REST = 15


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


def drop_resting(dishes: list[Dish], last_eaten: Mapping[int, date], start: date) -> list[Dish]:
    """start부터 짤 식단에서 최근 먹은 메뉴(REST_DAYS)를 빼요.

    기본 밥과 간식은 그대로 둬요 (단백질 보충 간식만 BOOST_REST_DAYS 쉬어요).

    last_eaten: 메뉴 id → 마지막으로 먹은(짜 둔) 날. start 뒤의 날(지우고 다시 만드는 식단)도 빼요.
    """

    def resting(d: Dish) -> bool:
        day = last_eaten.get(d.id)
        rest = REST_DAYS["main"] if is_stew(d) else REST_DAYS.get(d.slot_role)
        if d.slot_role == "snack" and PROTEIN_BOOST_TAG in d.tags:
            rest = BOOST_REST_DAYS
        if day is None or rest is None or PLAIN_RICE_TAG in d.tags:
            return False
        return (start - day).days <= rest

    return drop_where(dishes, resting, MIN_KEPT_AFTER_REST)


def drop_where(
    dishes: list[Dish], drop: Callable[[Dish], bool], min_kept: int = MIN_KEPT_PER_ROLE
) -> list[Dish]:
    """drop에 걸리는 메뉴를 빼요. 역할마다 남는 메뉴가 너무 적으면 그 역할은 그대로 둬요."""
    kept: dict[str, int] = defaultdict(int)
    for d in dishes:
        if not drop(d):
            kept[d.slot_role] += 1
    return [d for d in dishes if not drop(d) or kept[d.slot_role] < min_kept]


def by_role(dishes: Iterable[Dish]) -> dict[str, list[Dish]]:
    out: dict[str, list[Dish]] = defaultdict(list)
    for d in dishes:
        out[d.slot_role].append(d)
    return dict(out)
