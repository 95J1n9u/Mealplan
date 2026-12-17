"""장보기 목록: 식단의 재료 필요량 → 살 단위 → 매대별로 묶기 (명세서 "장보기 목록 만들기").

- 사용자 몫은 항목의 양(portion) × 메뉴 재료의 1인분 g, 가족 몫은 (가족 수 − 1) × 1인분 g이에요.
- 영양 계산에서 뺀 재료(국물 내고 건지는 멸치 등, in_nutrition=false)도 장보기에는 들어가요.
- 물은 목록에 넣지 않아요.
- 품종·산지·조리 상태만 다른 재료는 장보기 이름(app.display.buy_label)으로 한 줄에 합쳐요.
"""

import math
from collections import defaultdict
from collections.abc import Iterable
from dataclasses import dataclass

SKIP_FOOD_NAMES = frozenset({"물"})
# 한 주에 이만큼(g)도 안 쓰는 재료는 "조금만 쓰는 재료"로 따로 보여줘요 (장식·향 내기용이 많아요).
MINOR_NEED_G = 30.0
GRAM_STEP = 50.0


@dataclass(frozen=True)
class FoodInfo:
    id: int
    name: str
    aisle_code: str
    is_pantry: bool = False


@dataclass(frozen=True)
class BuyUnit:
    label: str  # 예: "15구 1판"
    grams: float


@dataclass
class ShoppingLine:
    food_id: int
    name: str
    aisle_code: str
    need_g: float
    pantry: bool = False
    buy_label: str | None = None
    buy_qty: float | None = None
    leftover_g: float | None = None
    display: str = ""


def needs_for(
    items: Iterable[tuple[int, float]],
    ingredients: dict[int, list[tuple[int, float]]],
    household_size: int = 1,
) -> dict[int, float]:
    """(메뉴 id, 양) 목록 → 재료별 필요 g."""
    family = max(household_size, 1) - 1
    out: dict[int, float] = defaultdict(float)
    for dish_id, portion in items:
        for food_id, grams in ingredients.get(dish_id, []):
            out[food_id] += grams * (portion + family)
    return dict(out)


def merge_needs(needs: dict[int, float], canonical: dict[int, int]) -> dict[int, float]:
    """장보기 이름이 같은 재료(품종·조리 상태만 다른 재료)를 대표 재료 한 줄로 합쳐요."""
    out: dict[int, float] = defaultdict(float)
    for food_id, grams in needs.items():
        out[canonical.get(food_id, food_id)] += grams
    return dict(out)


# 판매 단위 이름이 이것이면 그 무게(grams)씩 달아서 사요 (정육 코너 100g 단위).
# 장보기 줄의 buy_qty에는 개수 대신 산 무게(g)를 적어요.
BY_WEIGHT_LABEL = "정육 코너"


def choose_purchase(need_g: float, units: list[BuyUnit]) -> tuple[BuyUnit, int, float]:
    """남는 양이 가장 적은 살 단위를, 같으면 수량이 적은 쪽을 골라요. (단위, 수량, 남는 g)"""
    best: tuple[float, int, BuyUnit] | None = None
    for unit in units:
        qty = max(1, math.ceil(need_g / unit.grams - 1e-9))
        leftover = qty * unit.grams - need_g
        key = (round(leftover, 6), qty, unit)
        if best is None or key[:2] < best[:2]:
            best = key
    assert best is not None, "살 단위가 비어 있어요"
    leftover, qty, unit = best
    return unit, qty, leftover


def build_shopping_list(
    needs: dict[int, float],
    foods: dict[int, FoodInfo],
    purchase_units: dict[int, list[BuyUnit]] | None = None,
    count_units: dict[int, float] | None = None,
    aisle_order: dict[str, int] | None = None,
) -> list[ShoppingLine]:
    purchase_units = purchase_units or {}
    count_units = count_units or {}
    aisle_order = aisle_order or {}
    lines: list[ShoppingLine] = []
    for food_id, need in needs.items():
        food = foods[food_id]
        if food.name in SKIP_FOOD_NAMES or need <= 0:
            continue
        line = ShoppingLine(
            food_id=food_id,
            name=food.name,
            aisle_code=food.aisle_code,
            need_g=round(need, 1),
            pantry=food.is_pantry,
        )
        if food.is_pantry:
            line.display = f"{food.name} (집에 있는지 확인)"
        elif purchase_units.get(food_id):
            unit, qty, leftover = choose_purchase(need, purchase_units[food_id])
            line.buy_label, line.buy_qty, line.leftover_g = unit.label, qty, round(leftover, 1)
            if unit.label == BY_WEIGHT_LABEL:
                # 정육 코너에서 100g 단위로 달아 사요: 수량 대신 무게(g)를 적어요
                line.buy_qty = qty * unit.grams
            line.display = (
                f"{food.name} {unit.label} × {qty} (필요 {need:.0f}g, 남음 {leftover:.0f}g)"
            )
            if unit.label == BY_WEIGHT_LABEL:
                line.display = f"{food.name} 정육 코너 {line.buy_qty:.0f}g (필요 {need:.0f}g)"
        elif count_units.get(food_id):
            per = count_units[food_id]
            qty = max(1, math.ceil(need / per - 1e-9))
            line.buy_label, line.buy_qty = "개", qty
            line.leftover_g = round(qty * per - need, 1)
            line.display = f"{food.name} {qty}개 (필요 약 {need:.0f}g)"
        else:
            grams = max(GRAM_STEP, math.ceil(need / GRAM_STEP - 1e-9) * GRAM_STEP)
            line.buy_label, line.buy_qty = "g", grams
            line.leftover_g = round(grams - need, 1)
            line.display = f"{food.name} {grams:.0f}g"
        lines.append(line)
    lines.sort(key=lambda x: (x.pantry, aisle_order.get(x.aisle_code, 99), x.name))
    return lines
