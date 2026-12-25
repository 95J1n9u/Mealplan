"""엔진이 주고받는 값들."""

from collections.abc import Callable
from dataclasses import dataclass, field
from functools import wraps


@dataclass(frozen=True)
class Macros:
    kcal: float = 0.0
    protein: float = 0.0
    carb: float = 0.0
    fat: float = 0.0

    def __add__(self, other: "Macros") -> "Macros":
        return Macros(
            self.kcal + other.kcal,
            self.protein + other.protein,
            self.carb + other.carb,
            self.fat + other.fat,
        )

    def scaled(self, factor: float) -> "Macros":
        return Macros(
            self.kcal * factor, self.protein * factor, self.carb * factor, self.fat * factor
        )

    def rounded(self) -> "Macros":
        return Macros(
            round(self.kcal, 1), round(self.protein, 1), round(self.carb, 1), round(self.fat, 1)
        )


# 하루 목표도 같은 네 숫자예요.
Targets = Macros


@dataclass(frozen=True)
class BuyAmount:
    key: str  # 장보기 이름
    grams: float  # 1인분에 드는 양
    pack_g: float | None = None  # 가장 작은 판매 단위. None이면 무게로 사요
    # 산 날부터 쓸 수 있는 날 (냉동해 두는 재료는 냉동 기간까지, app/shelf_life.py)
    keep_days: int = 7
    # 냉장으로 오래 두는 재료 (ShelfLife.long_keep). 남아도 낭비로 치지 않아요.
    long_keep: bool = False


@dataclass(frozen=True)
class Dish:
    """검수된 메뉴 1개. 영양은 1인분 기준이에요."""

    id: int
    name: str
    slot_role: str
    per_serving: Macros
    portion_min: float = 0.5
    portion_max: float = 1.5
    # 정해진 크기로만 먹는 메뉴의 양(인분) 목록. 예: 즉석밥 130g·210g·300g.
    # 비어 있으면 portion_min~portion_max 사이 0.1인분 단위예요.
    portion_choices: tuple[float, ...] = ()
    # 마리로 사는 재료(오징어·생선)가 주재료인데 한 마리씩 통째로 쓰는 양이 메뉴 양 범위에 없어서
    # 반 마리 등이 남는 메뉴. 식단 후보에서 빼요 (planner/candidates.py).
    piece_leftover: bool = False
    cuisine: str = "korean"
    food_ids: frozenset[int] = frozenset()
    allergens: frozenset[str] = frozenset()
    tags: frozenset[str] = frozenset()
    # AI 카탈로그에 보여 줄 주재료 이름 (많이 들어가는 순, 양념 제외)
    main_foods: tuple[str, ...] = ()
    # 1인분을 먹을 때의 무게(g). 끓여서 날아가는 물은 빼요 (app/eaten_weight.py).
    # 화면에 양(g)을 보여 주고 한 끼 무게를 제한할 때 써요.
    serving_g: float | None = None
    # 국물 요리 (국·탕·찌개·죽·국수 등). 한 끼에 하나만 넣어요.
    liquid: bool = False
    # 장보기 이름(app.display.buy_label) 중 살 것: 양념·물을 뺀 재료.
    # 한 주 재료를 겹치게 짤 때 써요.
    buy_keys: frozenset[str] = frozenset()
    # 살 재료마다 1인분 양·판매 단위·보관 기간. 산 재료의 남은 양을 따라가며
    # 남은 재료를 쓰는 메뉴를 고를 때 써요 (planner/rule_picker.py).
    buy_amounts: tuple["BuyAmount", ...] = ()
    # 냉동해 두고 먹기 좋은 메뉴 (app/freezer.py). 밀프렙 반복 끼니에는 이것만 넣어요.
    freezable: bool = True
    # 아침에 넣어도 되는 메뉴, 점심 도시락으로 싸기 좋은 메뉴 (app/meal_fit.py)
    breakfast_ok: bool = True
    lunchbox_ok: bool = True
    # 만들기 난이도: 1 쉬움, 2 보통, 3 어려움 (app/cook_effort.py)
    effort: int = 2
    # 요리 대회 레시피처럼 집에서 잘 안 해 먹는 메뉴 (app/familiar.py). 아주 가끔만 골라요.
    unusual: bool = False
    # 1인분에 든 채소(g, app/vegetables.py)와 나트륨(mg, 재료 표 값). 영양을 고르게 볼 때 써요.
    veg_g: float = 0.0
    sodium_mg: float = 0.0


def per_dish[T](fn: Callable[[Dish], T]) -> Callable[[Dish], T]:
    """메뉴 하나만 보고 정해지는 값을 그 메뉴에 기억해 둬요 (Dish는 바뀌지 않아요).

    식단 하나를 짜며 같은 메뉴의 주재료·조리법을 수십만 번 다시 구했어요 (2026-12-25).
    돌려주는 값은 바꿀 수 없는 것(문자열, frozenset 등)이어야 해요.
    """
    key = f"_{fn.__name__}"

    @wraps(fn)
    def cached(dish: Dish) -> T:
        memo = dish.__dict__
        if key not in memo:
            memo[key] = fn(dish)
        return memo[key]

    return cached


# 끼니 자리에 붙는 조건: 이 조건을 모두 만족하는 메뉴만 그 끼니에 넣어요.
NEED_FREEZER = "freezer"  # 밀프렙 반복 끼니 (냉동 추천)
NEED_BREAKFAST = "breakfast"  # 아침
NEED_LUNCHBOX = "lunchbox"  # 점심 도시락
NEED_STEW = "stew"  # 주반찬 없이 "밥 + 찌개"로 먹는 끼니: 국은 건더기가 든든한 것만
# 국·찌개 1인분 단백질이 이만큼 이상이면 주반찬 없이 밥과 먹어도 한 끼가 돼요
# (순두부찌개·김치찌개·대구탕은 되고, 콩나물국·미역국은 안 돼요)
STEW_MIN_PROTEIN_G = 12.0
# 끼니 번호 → 조건
SlotNeeds = dict[int, frozenset[str]]


@per_dish
def is_stew(dish: Dish) -> bool:
    """밥과 먹으면 한 끼가 되는 든든한 국·찌개."""
    return dish.slot_role == "soup" and dish.per_serving.protein >= STEW_MIN_PROTEIN_G


def fits(dish: Dish, need: frozenset[str]) -> bool:
    """메뉴가 끼니 조건을 모두 만족하는지."""
    return (
        (NEED_FREEZER not in need or dish.freezable)
        and (NEED_BREAKFAST not in need or dish.breakfast_ok)
        and (NEED_LUNCHBOX not in need or dish.lunchbox_ok)
        and (NEED_STEW not in need or dish.slot_role != "soup" or is_stew(dish))
    )


# 어느 집에나 있고 여러 요리에 두루 쓰는 양념 채소 (장보기 이름). 메뉴를 고를 때 "새로 살 재료"로
# 세지 않아요. 세면 양념한 요리가 불리해서 두부 구이·양배추찜처럼 재료 하나짜리 메뉴만 되풀이해서
# 나왔어요 (2026-12-24). 장보기 목록에는 쓰는 만큼 그대로 나와요.
COMMON_KEYS = frozenset({"마늘", "양파", "대파", "참깨"})


def shop_keys(dish: Dish) -> frozenset:
    """장보기 재료 열쇠. 카탈로그에서 읽은 메뉴는 장보기 이름, 아니면(시험용) 재료 id예요."""
    return dish.buy_keys or dish.food_ids


def new_shop_keys(dish: Dish) -> frozenset:
    """새로 사는 값을 매길 재료: 흔한 양념 채소(COMMON_KEYS)는 빼요."""
    return shop_keys(dish) - COMMON_KEYS


@dataclass(frozen=True)
class MealPrep:
    """밀프렙: 고른 끼니를 batch_days일씩 같은 메뉴·같은 양으로 반복해요.

    한 주를 batch_days일씩 나눠(예: 3일 → 1~3일, 4~6일, 7일) 각 묶음의 첫날에 고른
    메뉴와 양을 묶음의 다른 날에 그대로 넣어요. 다른 끼니로 하루 목표를 맞춰요.
    냉동 보관 기준이라 반복 끼니에는 냉동 추천 메뉴(Dish.freezable)만 넣어요.
    """

    slots: tuple[int, ...]
    batch_days: int

    def followers(self, day_index: int, days: int) -> range:
        """day_index가 묶음의 첫날이면 같은 묶음의 나머지 날들, 아니면 빈 범위."""
        if day_index % self.batch_days:
            return range(0)
        return range(day_index + 1, min(day_index + self.batch_days, days))

    def freezer_slots(self, day_index: int, days: int) -> frozenset[int]:
        """이날 냉동 추천 메뉴만 넣어야 하는 끼니: 뒤에 반복할 날이 있는 묶음 첫날의 반복 끼니."""
        return frozenset(self.slots) if self.followers(day_index, days) else frozenset()


@dataclass
class PlanItem:
    dish: Dish
    portion: float = 1.0
    # True면 양을 바꾸지 않아요 (고정한 끼니, 먹은 걸로 고친 끼니).
    fixed: bool = False

    @property
    def macros(self) -> Macros:
        return self.dish.per_serving.scaled(self.portion)


@dataclass
class PlanMeal:
    slot_index: int
    label: str
    kcal_share: float
    items: list[PlanItem] = field(default_factory=list)
    # planned / locked / eaten / skipped
    state: str = "planned"
    # 밥을 뺀 메뉴가 이보다 많으면 되도록 피해요 (1인 가구는 3개, templates.max_dishes)
    max_dishes: int = 4

    @property
    def macros(self) -> Macros:
        total = Macros()
        for item in self.items:
            total = total + item.macros
        return total

    @property
    def grams(self) -> float:
        """먹는 무게 합계 (무게를 모르는 메뉴는 0으로 쳐요)."""
        return sum((item.dish.serving_g or 0.0) * item.portion for item in self.items)


@dataclass
class PlanDay:
    meals: list[PlanMeal]
    targets: Targets
    within_tolerance: bool = False
    # 흠 점수 (planner/quality.py). 작을수록 먹기 좋은 하루예요
    flaws: float = 0.0

    @property
    def macros(self) -> Macros:
        total = Macros()
        for meal in self.meals:
            total = total + meal.macros
        return total
