"""이번 주 장바구니: 적은 재료로 여러 메뉴를 만들 수 있게 재료를 먼저 정해요.

메뉴를 먼저 고르고 재료를 사면 메뉴마다 다른 재료가 붙어 장보기가 길어지고, 조금 쓰고 남는
재료가 많아요. 그래서 한 주를 짜기 전에 재료(장보기 이름) 묶음을 먼저 고르고, 그 재료만으로
만들 수 있는 메뉴 안에서 식단을 짜요.

고르는 방법 (욕심쟁이):
- 앞 식단에서 남은 재료, 흔한 양념 채소(COMMON_KEYS), 이번 주 기본 밥(BASKET_RICE_TYPES가지)은
  처음부터 넣어요.
- 역할(주반찬·반찬·국·한 그릇·간식)마다, 끼니 조건(아침·도시락·밀프렙)마다 한 주에 필요한 만큼
  서로 다른 메뉴를 만들 수 있을 때까지, "새로 사야 할 재료는 적고 쓸모(아직 모자란 역할을 채우고,
  덤으로 만들 수 있게 되는 메뉴)는 큰" 메뉴의 재료를 하나씩 더해요.
- 주반찬·한 그릇 요리의 단백질 재료(닭·돼지·소·생선 등, combo.protein_family)가 MIN_FAMILIES가지
  이상 되게 해요 (연어 요리만 여러 개 열려 매일 연어가 나오지 않게).
- 주반찬·채소 반찬은 같은 주재료 메뉴를 몇 가지까지만 세어(Need.per_food), 채소가 가지 하나로
  몰리지 않게 해요.
- 큰 묶음(1봉 500g 등)을 사서 조금만 쓰는 재료는 비싸게 쳐요.
- 입맛·목표·쉬운 요리 가중치(RulePicker.weight)를 곱하고, 흔들어서 식단마다 장바구니가 달라요.

이 묶음으로 만든 식단이 하루 목표를 못 맞추면 week.plan_days_with_basket이 묶음을 넓혀 다시 짜요.
"""

import math
import random
from collections import Counter
from collections.abc import Iterable
from dataclasses import dataclass

from app.planner.combo import feature_foods, food_uses_free, protein_family
from app.planner.rule_picker import (
    BOOST_ALL_GOALS,
    VEG_SIDE_G,
    RulePicker,
    _bought,
    is_boost,
    light_boost,
)
from app.planner.templates import PLAIN_RICE_TAG, PROTEIN_BOOST_TAG, SlotSpec
from app.planner.types import (
    COMMON_KEYS,
    NEED_BREAKFAST,
    NEED_FREEZER,
    NEED_LUNCHBOX,
    NEED_STEW,
    Dish,
    SlotNeeds,
    is_stew,
)

# 이번 주에 먹는 기본 밥 가짓수 (흰쌀밥 + 잡곡밥 하나)
BASKET_RICE_TYPES = 2
# 큰 묶음을 사서 조금 쓰는 재료의 값: 1 + 이 값 × (묶음 / 한 번에 쓰는 양이 클수록, 최대 1)
BIG_PACK_COST = 3.0
# 덤으로 만들 수 있게 되는 메뉴 하나의 쓸모 (모자란 역할을 채우는 메뉴는 1).
# 여러 메뉴에 두루 쓰는 재료를 고르게 해요 (적은 재료로 다양하게: 0.15 → 0.3에서 3일 식단
# 장보기 줄 수는 그대로, 메뉴 가짓수는 늘었어요)
BONUS_COVER = 0.3
# 한 주에 산 양의 이만큼도 못 쓰는 재료는 빼고 다시 짜 봐요
LOW_USE_SHARE = 0.25
# 그 재료를 쓰는 메뉴가 이만큼 이하일 때만 (여러 메뉴에 쓰는 재료는 둬요)
LOW_USE_MAX_DISHES = 2
# 주반찬·한 그릇 요리의 단백질 재료 종류 가짓수 (짧은 식단, LONG_DAYS일 이상 식단)
MIN_FAMILIES = 3
MIN_FAMILIES_LONG = 4
LONG_DAYS = 5
FAMILY_ROLES = ("main", "one_dish")
# 메뉴 가중치를 흔드는 폭: 가중치에 exp(정규분포(0, JITTER))를 곱해요.
# 0.35배 안쪽으로만 흔들 때는 값싼 재료 묶음(양배추·닭가슴살…)이 매번 뽑혀서
# 새로 만들 때마다 식단이 비슷했어요 (2026-12-22).
JITTER = 0.7


@dataclass(frozen=True)
class Need:
    """장바구니가 채워야 할 조건: role 역할이고 need 끼니 조건에 맞는 메뉴가 count가지 이상."""

    role: str
    count: int
    need: str | None = None  # NEED_BREAKFAST 등. None이면 조건 없음
    tag: str | None = None  # 이 태그가 붙은 메뉴 (단백질 보충)
    light: bool = False  # 보통 음식 보충만 (rule_picker.light_boost)
    boost_no_egg: bool = False  # 달걀 말고 단백질을 채울 메뉴 (두부 반찬 등)
    min_veg_g: float = 0.0  # 1인분에 채소가 이만큼 이상인 메뉴
    # 같은 주재료 메뉴는 이만큼까지만 세요 (0이면 다 세요). 가지 하나로 반찬이 다섯 가지 열려서
    # 채소 반찬 조건을 가지로만 채우고, 3일 내내 가지가 나왔어요 (2026-12-25)
    per_food: int = 0

    def ok(self, dish: Dish) -> bool:
        if self.role != "*" and dish.slot_role != self.role:
            return False
        if self.tag is not None and self.tag not in dish.tags:
            return False
        if self.light and not light_boost(dish):
            return False
        if self.boost_no_egg and not (is_boost(dish) and protein_family(dish) != "egg"):
            return False
        if dish.veg_g < self.min_veg_g:
            return False
        if self.need == NEED_BREAKFAST:
            return dish.breakfast_ok
        if self.need == NEED_LUNCHBOX:
            return dish.lunchbox_ok
        if self.need == NEED_FREEZER:
            return dish.freezable
        if self.need == NEED_STEW:
            return is_stew(dish)
        return True

    def count_of(self, dishes: Iterable[Dish]) -> tuple[int, Counter[str]]:
        """조건에 맞는 메뉴 수와 주재료마다 센 수 (per_food까지만)."""
        foods: Counter[str] = Counter()
        n = 0
        for d in dishes:
            if not self.ok(d) or self.full(d, foods):
                continue
            n += 1
            if food := first_food(d):
                foods[food] += 1
        return n, foods

    def full(self, dish: Dish, foods: Counter[str]) -> bool:
        """이 메뉴의 주재료로 이미 per_food가지를 채웠는지."""
        food = first_food(dish)
        return bool(self.per_food and food and foods[food] >= self.per_food)


def first_food(dish: Dish) -> str | None:
    """메뉴에서 가장 눈에 띄는 주재료 하나."""
    feature = feature_foods(dish)
    return next((f for f in dish.main_foods if f in feature), None)


def basket_needs(
    specs: tuple[SlotSpec, ...],
    needs: Iterable[SlotNeeds],
    days: int,
    scale: float = 1.0,
    goal: str | None = None,
    solo: bool = False,
) -> list[Need]:
    """한 주 끼니 수로 역할별로 필요한 메뉴 가짓수를 어림해요. scale로 넉넉하게 늘려요.

    단백질 보충 메뉴 재료는 근육 늘리기만 아무거나, 다른 목표는 보통 음식(달걀·두부·요거트)만
    미리 담아요. 늘 닭가슴살을 담아서 닭가슴살 요리가 자주 나왔어요 (2026-12-24).
    """
    meals = sum(1 for s in specs if s.kind == "meal") * days
    breakfasts = sum(1 for s in specs if s.kind == "breakfast") * days
    snacks = sum(1 for s in specs if s.kind == "snack") * days

    def n(x: float) -> int:
        return max(1, math.ceil(x * scale))

    per_food = food_uses_free(days)
    out = [
        Need("main", n(meals * 0.45 + breakfasts * 0.3 + 2), per_food=per_food),
        Need("side", n((meals + breakfasts) * 0.45 + 3)),
        # 끼니마다 채소 반찬 하나쯤 (optimizer.VEG_MEAL_MIN_G)
        Need("side", n(meals * 0.6 + 1), min_veg_g=VEG_SIDE_G, per_food=per_food),
        # 국은 끼니마다 다른 국이 되게 넉넉히 (국 재료는 미역·두부·무처럼 다른 요리에도 써요)
        # 1인 가구는 국을 밥과 먹는 든든한 찌개로만 넣으니(templates.STEW_PATTERN) 찌개만 몇 가지
        Need("soup", n(meals * 0.15), need=NEED_STEW)
        if solo
        else Need("soup", n(meals * 0.45 + breakfasts * 0.5 + 1)),
        Need("one_dish", n(meals * 0.2 + 2)),
        Need("*", 2, tag=PROTEIN_BOOST_TAG, light=goal not in BOOST_ALL_GOALS),
    ]
    # 장바구니에 달걀만 있으면 날마다 달걀로 단백질을 채워요
    out.append(Need("*", 2, light=True, boost_no_egg=True))
    if snacks:
        out.append(Need("snack", n(snacks / 3 + 2)))
    slot_needs = {need for day in needs for ns in day.values() for need in ns}
    for need in sorted(slot_needs):
        # 조건이 붙은 끼니(아침·도시락 점심·밀프렙 반복 끼니)를 채울 메뉴
        out.append(Need("*", n(5), need=need))
    return out


def _pack_cost(dish: Dish, key: str) -> float:
    amount = next((a for a in dish.buy_amounts if a.key == key), None)
    if amount is None or not amount.pack_g or amount.grams <= 0 or amount.long_keep:
        return 1.0
    return 1.0 + BIG_PACK_COST * min(1.0, amount.pack_g / (amount.grams * 4) - 0.25)


def pick_basket(
    candidates: list[Dish],
    picker: RulePicker,
    needs: list[Need],
    rng: random.Random,
    start_keys: Iterable[str] = (),
    min_families: int = 0,
) -> tuple[set[str], list[Dish]]:
    """장바구니 재료와 그 재료로 만들 수 있는 메뉴 목록을 돌려줘요.

    재료가 없는 메뉴(양념만 쓰는 메뉴)는 언제나 만들 수 있어요. min_families: 주반찬·한 그릇
    요리의 단백질 재료 종류가 이만큼 될 때까지 채워요.
    """
    keys = {d.id: frozenset(d.buy_keys) for d in candidates}
    rice_pool = [d for d in candidates if PLAIN_RICE_TAG in d.tags]
    rice = _pick_rice(rice_pool, picker, rng)
    rice_ids = {d.id for d in rice}
    usable = [d for d in candidates if PLAIN_RICE_TAG not in d.tags or d.id in rice_ids]
    basket: set[str] = set(start_keys) | COMMON_KEYS
    for d in rice:
        basket |= keys[d.id]
    weight = {d.id: picker.weight(d) * math.exp(rng.gauss(0, JITTER)) for d in usable}

    def covered() -> list[Dish]:
        return [d for d in usable if keys[d.id] <= basket]

    while True:
        have = covered()
        counts = [nd.count_of(have) for nd in needs]
        short = {i: max(0, nd.count - counts[i][0]) for i, nd in enumerate(needs)}
        families = {protein_family(d) for d in have if d.slot_role in FAMILY_ROLES} - {None}
        family_short = len(families) < min_families
        if not any(short.values()) and not family_short:
            break
        best: tuple[float, Dish] | None = None
        open_dishes = [d for d in usable if not keys[d.id] <= basket]
        scored = []
        for d in open_dishes:
            gain = sum(
                1
                for i, nd in enumerate(needs)
                if short[i] and nd.ok(d) and not nd.full(d, counts[i][1])
            )
            if family_short and d.slot_role in FAMILY_ROLES:
                fam = protein_family(d)
                gain += fam is not None and fam not in families
            if not gain:
                continue
            missing = keys[d.id] - basket
            cost = sum(_pack_cost(d, k) for k in missing)
            scored.append((gain * weight[d.id] / cost, d, missing, cost))
        if not scored:
            break  # 더 채울 수 없어요 (후보가 모자란 역할)
        scored.sort(key=lambda t: -t[0])
        # 덤 메뉴까지 셈하는 건 앞쪽 후보만 (느려지지 않게)
        for base, d, missing, cost in scored[:25]:
            after = basket | missing
            bonus = sum(weight[o.id] for o in open_dishes if o.id != d.id and keys[o.id] <= after)
            score = base + BONUS_COVER * bonus / cost
            if best is None or score > best[0]:
                best = (score, d)
        assert best is not None
        basket |= keys[best[1].id]
    return basket, covered()


def _pick_rice(pool: list[Dish], picker: RulePicker, rng: random.Random) -> list[Dish]:
    """이번 주 기본 밥: 흰쌀밥이 있으면 넣고, 나머지는 가중치대로 골라요."""
    if len(pool) <= BASKET_RICE_TYPES:
        return pool
    out = [d for d in pool if d.name == "흰쌀밥"][:1]
    rest = [d for d in pool if d not in out]
    while len(out) < BASKET_RICE_TYPES and rest:
        d = rng.choices(rest, weights=[picker.weight(x) for x in rest], k=1)[0]
        out.append(d)
        rest.remove(d)
    return out


def low_use_keys(dishes_and_portions: Iterable[tuple[Dish, float]]) -> set[str]:
    """한 주 식단에서 판매 단위로 사서 조금만(LOW_USE_SHARE 미만) 쓰는 재료 (오래 두는 재료 빼고).

    그 재료를 쓰는 메뉴가 LOW_USE_MAX_DISHES가지 이하일 때만 골라요.
    """
    used: dict[str, float] = {}
    pack: dict[str, float | None] = {}
    users: dict[str, set[int]] = {}
    for dish, portion in dishes_and_portions:
        for a in dish.buy_amounts:
            if a.long_keep:  # 오래 두는 재료는 남아도 다음 식단에서 써요
                continue
            used[a.key] = used.get(a.key, 0.0) + a.grams * portion
            pack[a.key] = a.pack_g
            users.setdefault(a.key, set()).add(dish.id)
    return {
        k
        for k, g in used.items()
        if g > 0
        and len(users[k]) <= LOW_USE_MAX_DISHES
        and pack[k]
        and g < LOW_USE_SHARE * _bought(g, pack[k])
    }
