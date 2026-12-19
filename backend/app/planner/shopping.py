"""장보기 목록: 식단의 재료 필요량 → 살 단위 → 매대별로 묶기 (명세서 "장보기 목록 만들기").

- 사용자 몫은 항목의 양(portion) × 메뉴 재료의 1인분 g, 가족 몫은 (가족 수 − 1) × 1인분 g이에요.
- 영양 계산에서 뺀 재료(국물 내고 건지는 멸치 등, in_nutrition=false)도 장보기에는 들어가요.
- 물은 목록에 넣지 않아요.
- 품종·산지·조리 상태만 다른 재료는 장보기 이름(app.display.buy_label)으로 한 줄에 합쳐요.
"""

import math
import re
from collections import defaultdict
from collections.abc import Iterable
from dataclasses import dataclass

SKIP_FOOD_NAMES = frozenset({"물"})
# 한 주에 이만큼(g)도 안 쓰는 재료는 "조금만 쓰는 재료"로 따로 보여줘요 (장식·향 내기용이 많아요).
MINOR_NEED_G = 30.0
GRAM_STEP = 50.0
# 판매 단위 이름에서 낱개 수를 읽어요.
# "10구" → 10구, "1마리(250g)" → 1마리, "손질 반 마리(150g)" → 0.5마리
_PIECE_RE = re.compile(r"(\d+|반)\s*(구|마리)")


def piece_of(units: Iterable["BuyUnit"]) -> tuple[float, str] | None:
    """낱개(구·마리)로 파는 재료면 (한 개 g, 세는 말). 아니면 None.

    한 개 무게는 낱개 단위 중 가장 작은 것에서 구해요 (예: 10구 500g → 1구 50g).
    """
    best: tuple[float, str] | None = None
    for unit in units:
        m = _PIECE_RE.search(unit.label)
        if not m:
            continue
        count = 0.5 if m.group(1) == "반" else float(m.group(1))
        per = unit.grams / count
        if best is None or per < best[0]:
            best = (per, m.group(2))
    return best


def smallest_piece_g(units: Iterable["BuyUnit"]) -> float | None:
    """마리로 파는 재료의 가장 작은 낱개 단위 무게 (예: 반 마리 150g).

    메뉴 양을 이 단위로 맞춰요.
    """
    sizes = [u.grams for u in units if (m := _PIECE_RE.search(u.label)) and m.group(2) == "마리"]
    return min(sizes) if sizes else None


def _count(n: float) -> str:
    return f"{round(n * 2) / 2:g}"


def piece_texts(
    piece: tuple[float, str] | None, need_g: float, leftover_g: float | None
) -> tuple[str | None, str | None]:
    """낱개로 파는 재료면 필요량·남는 양을 개수로 (예: 달걀 420g, 남음 80g → "9구", "1구").

    달걀(구)은 필요량을 올려서 세고, 마리는 반 마리 단위로 보여줘요. 남는 양은 산 개수 − 필요 개수.
    낱개 재료가 아니면 (None, None), 남는 게 없으면 남는 양은 None이에요.
    """
    if piece is None:
        return None, None
    per, word = piece
    bought = (need_g + (leftover_g or 0.0)) / per
    if word == "구":
        need = float(math.ceil(need_g / per - 1e-6)) if need_g > 0 else 0.0
        bought = float(round(bought))
    else:
        need = round(need_g / per * 2) / 2
        bought = round(bought * 2) / 2
    left = bought - need
    need_text = f"{_count(need)}{word}" if need > 0 else None
    return need_text, (f"{_count(left)}{word}" if left >= 0.5 else None)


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
    whole: dict[int, tuple[int, float]] | None = None,
    family_portion: dict[int, float] | None = None,
) -> dict[int, float]:
    """(메뉴 id, 양) 목록 → 재료별 필요 g.

    whole: 통째로 사는 메뉴 id → (살 재료 id, 1인분 g). 기본 밥(잡곡밥 등)은
    쌀·잡곡을 따로 사지 않고 즉석밥 하나로 사니, 메뉴 무게 전부를 그 재료(즉석밥) 필요량으로 쳐요.
    family_portion: 가족 한 명 몫이 1인분이 아닌 메뉴 (즉석밥·마리 단위로 먹는 메뉴는 1인분에 가장
    가까운 정해진 양). 없으면 1인분.
    """
    family = max(household_size, 1) - 1
    whole = whole or {}
    family_portion = family_portion or {}
    out: dict[int, float] = defaultdict(float)
    for dish_id, portion in items:
        total = portion + family * family_portion.get(dish_id, 1.0)
        if dish_id in whole:
            food_id, serving_g = whole[dish_id]
            out[food_id] += serving_g * total
            continue
        for food_id, grams in ingredients.get(dish_id, []):
            out[food_id] += grams * total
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


# 남는 양을 계산하는 눈금(g). 살 단위 조합은 이 눈금으로 찾아요.
_COMBO_GRID_G = 10
# 조합을 찾을 때 볼 수 있는 가장 큰 양 (이보다 크면 단위 하나로만 사요)
_COMBO_MAX_G = 40000


def choose_purchase(need_g: float, units: list[BuyUnit]) -> tuple[list[tuple[BuyUnit, int]], float]:
    """남는 양이 가장 적게, 같으면 봉지 수가 적게 살 단위를 섞어 골라요. ([(단위, 수량)], 남는 g)

    예: 즉석밥 300g + 130g, 달걀 30구 + 10구. 정육 코너(무게로 사기)는 다른 단위와 섞지 않아요.
    """
    by_weight = [u for u in units if u.label == BY_WEIGHT_LABEL]
    packs = [u for u in units if u.label != BY_WEIGHT_LABEL]
    options: list[tuple[float, int, list[tuple[BuyUnit, int]]]] = []
    for unit in by_weight:
        qty = max(1, math.ceil(need_g / unit.grams - 1e-9))
        options.append((qty * unit.grams - need_g, qty, [(unit, qty)]))
    if packs:
        combo = _best_combo(need_g, packs)
        if combo is not None:
            options.append(combo)
        else:  # 너무 많아서 조합을 못 찾으면 단위 하나로
            for unit in packs:
                qty = max(1, math.ceil(need_g / unit.grams - 1e-9))
                options.append((qty * unit.grams - need_g, qty, [(unit, qty)]))
    assert options, "살 단위가 비어 있어요"
    leftover, _, picks = min(options, key=lambda o: (round(o[0], 6), o[1], len(o[2])))
    return picks, leftover


def _best_combo(
    need_g: float, units: list[BuyUnit]
) -> tuple[float, int, list[tuple[BuyUnit, int]]] | None:
    """봉지 수가 가장 적은 조합을 무게마다 구해(무한 배낭), 필요량 이상 중 가장 가벼운 걸 골라요."""
    grid = _COMBO_GRID_G
    sizes = [max(1, round(u.grams / grid)) for u in units]
    # 양을 소수로 나눠 곱하면 0.01g쯤 넘칠 수 있어서 0.5g은 봐줘요 (3마리 300.01g → 3마리)
    target = max(1, math.ceil((need_g - 0.5) / grid))
    top = target + max(sizes)
    if top * grid > _COMBO_MAX_G:
        return None
    inf = math.inf
    count = [inf] * (top + 1)
    last = [-1] * (top + 1)
    count[0] = 0
    for total in range(1, top + 1):
        for i, size in enumerate(sizes):
            if size <= total and count[total - size] + 1 < count[total]:
                count[total] = count[total - size] + 1
                last[total] = i
    for total in range(target, top + 1):
        if count[total] < inf:
            qty: dict[int, int] = defaultdict(int)
            t = total
            while t > 0:
                qty[last[t]] += 1
                t -= sizes[last[t]]
            picks = [(units[i], q) for i, q in sorted(qty.items())]
            bought = sum(u.grams * q for u, q in picks)
            return max(0.0, bought - need_g), int(count[total]), picks
    return None


# "즉석밥 6개(1.26kg)", "30구"처럼 개수가 든 살 단위: (이름, 개수, 셈 단위)
_COUNT_LABEL = re.compile(
    r"^(?P<name>.*?)\s*(?P<n>\d+)(?P<unit>개|구|마리|팩|봉|캔|병|장)(\([^)]*\))?$"
)


def _merge_counts(picks: list[tuple[BuyUnit, int]]) -> str | None:
    """같은 물건을 묶음 크기만 다르게 섞으면 개수를 합쳐 적어요.

    예: 즉석밥 6개 묶음 1 + 1개 2 → "즉석밥 8개 (6개입 + 낱개 2)",
    달걀 30구 + 10구 → "40구 (30구 + 10구)".
    """
    parsed = [(_COUNT_LABEL.match(u.label), q) for u, q in picks]
    if any(m is None for m, _ in parsed):
        return None
    names = {m["name"] for m, _ in parsed}
    units = {m["unit"] for m, _ in parsed}
    if len(names) != 1 or len(units) != 1:
        return None
    name, unit = names.pop(), units.pop()
    total = sum(int(m["n"]) * q for m, q in parsed)
    parts = []
    for m, q in sorted(parsed, key=lambda p: -int(p[0]["n"])):
        n = int(m["n"])
        part = f"{n}구" if unit == "구" else "낱개" if n == 1 else f"{n}{unit}입"
        if n == 1 and unit != "구":
            parts.append(f"{part} {q}")
        else:
            parts.append(part if q == 1 else f"{part} × {q}")
    head = f"{name} {total}{unit}".strip()
    return f"{head} ({' + '.join(parts)})"


def buy_label_of(picks: list[tuple[BuyUnit, int]]) -> tuple[str, float]:
    """살 단위 조합 → (장보기 줄의 buy_label, buy_qty). 섞으면 "A × 1 + B × 2", 수량은 1이에요.

    같은 물건의 묶음 크기만 다르면 "즉석밥 8개 (6개입 + 낱개 2)"처럼 개수를 합쳐요.
    """
    if len(picks) == 1:
        unit, qty = picks[0]
        return unit.label, qty
    merged = _merge_counts(picks)
    if merged is not None:
        return merged, 1
    return " + ".join(f"{u.label} × {q}" for u, q in picks), 1


def buy_text(label: str | None, qty: float | None, need_g: float) -> str:
    """장보기 줄에 보여 줄 살 양 (예: "10구", "즉석밥 중간 공기(210g) × 3", "정육 코너 400g")."""
    if label is None or qty is None:
        return f"{round(need_g)}g"
    n = f"{qty:g}"
    if label == "g":
        return f"{n}g"
    if label == BY_WEIGHT_LABEL:
        return f"정육 코너 {n}g"
    if label == "개":
        return f"{n}개"
    if " × " in label or qty == 1:
        return label
    return f"{label} × {n}"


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
            picks, leftover = choose_purchase(need, purchase_units[food_id])
            line.buy_label, line.buy_qty = buy_label_of(picks)
            line.leftover_g = round(leftover, 1)
            if line.buy_label == BY_WEIGHT_LABEL:
                # 정육 코너에서 100g 단위로 달아 사요: 수량 대신 무게(g)를 적어요
                line.buy_qty = picks[0][1] * picks[0][0].grams
            line.display = f"{food.name} {buy_text(line.buy_label, line.buy_qty, need)}"
            if leftover >= 1:
                line.display += f" (필요 {need:.0f}g, 남음 {leftover:.0f}g)"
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
