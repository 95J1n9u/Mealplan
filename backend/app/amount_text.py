"""식단 메뉴 양을 생활 단위로 적어요: 즉석밥 1개, 고등어 반 마리, 달걀 2개, 1인분 반.

그램은 정확하지만 부엌에서 감이 안 와요. 화면에는 이 문구를 먼저 보여 주고 그램은 옆에 작게 둬요.
"""

from dataclasses import dataclass

from app.planner.templates import RICE_BOWL_G

# 한 재료가 1인분 무게의 이만큼 이상이면 그 재료 개수로 적어요 (삶은 달걀 → 달걀 2개)
COUNT_MAIN_SHARE = 0.7
# 개수로 셀 만큼 큰 재료 (새우 15g처럼 작은 건 개수가 많아서 인분으로 적어요)
COUNT_MIN_ONE_G = 40.0
COUNT_MAX = 6
# 이만큼 큰 재료는 반 개도 적어요 (바나나 반 개). 달걀처럼 작은 건 한 개 단위예요.
HALF_OK_ONE_G = 100.0


@dataclass(frozen=True)
class AmountInfo:
    """메뉴 하나를 생활 단위로 적는 데 필요한 것."""

    plain_rice: bool = False
    # 마리로 사는 주재료: (이름, 1인분에 드는 g, 한 마리 g)
    piece: tuple[str, float, float] | None = None
    # 개수로 세는 주재료: (이름, 1인분에 드는 g, 1개 g)
    count: tuple[str, float, float] | None = None


def _half_steps(n: float) -> float:
    return round(n * 2) / 2


def _count_ko(n: float, unit: str) -> str:
    """0.5 → 반 마리, 1.5 → 1마리 반, 2 → 2마리"""
    whole = int(n)
    half = n - whole >= 0.5
    if whole == 0:
        return f"반 {unit}"
    return f"{whole}{unit}{' 반' if half else ''}"


def amount_text(portion: float, grams: float | None, info: AmountInfo | None) -> str | None:
    """portion(인분)과 먹는 무게로 생활 단위 문구를 만들어요. 직접 입력한 메뉴는 None."""
    if portion <= 0:
        return None
    if info is not None and info.plain_rice and grams:
        if abs(grams - RICE_BOWL_G[1]) <= 15:
            return "즉석밥 큰 공기 1개"
        if len(RICE_BOWL_G) > 2 and abs(grams - RICE_BOWL_G[2]) <= 10:
            return "즉석밥 작은 공기 1개"
        n = _half_steps(grams / RICE_BOWL_G[0])
        if n >= 0.5 and abs(n * RICE_BOWL_G[0] - grams) <= 0.15 * grams:
            return f"즉석밥 {_count_ko(n, '개')}"
    if info is not None and info.piece is not None:
        name, per_serving, piece_g = info.piece
        n = _half_steps(portion * per_serving / piece_g)
        if n >= 0.5:
            return f"{name} {_count_ko(n, '마리')}"
    if info is not None and info.count is not None:
        name, per_serving, one_g = info.count
        raw = portion * per_serving / one_g
        n = _half_steps(raw) if one_g >= HALF_OK_ONE_G else float(round(raw))
        if one_g >= COUNT_MIN_ONE_G and 0.5 <= n <= COUNT_MAX and abs(n - raw) <= 0.3:
            return f"{name} {_count_ko(n, '개')}"
    n = _half_steps(portion)
    if n < 0.5:
        return "조금"
    about = "" if abs(n - portion) < 0.05 else "약 "
    return f"{about}{_count_ko(n, '인분')}"


def count_label_fits(dish_name: str, label: str) -> bool:
    """개수로 적을 재료 이름의 부위(괄호 안)가 메뉴 이름에 있어야 개수로 적어요.

    닭안심 메뉴는 영양 자료에 안심이 없어 닭가슴살 재료를 써요. 그대로 적으면
    "닭고기 (가슴) 1개"로 나와서, 이럴 때는 인분으로 적어요.
    """
    if "(" not in label:
        return True
    parts = label[label.index("(") + 1 : label.rindex(")")].split(",")
    return all(p.strip() in dish_name for p in parts if p.strip())


async def load_amount_infos(session, dish_ids) -> dict[int, AmountInfo]:
    """메뉴 id → 생활 단위 정보. 식단 화면을 만들 때 한 번에 읽어요."""
    from collections import defaultdict

    from sqlalchemy import select

    from app.display import buy_label
    from app.models import Dish, DishIngredient, Food, FoodUnit
    from app.planner.catalog import _piece_sizes
    from app.planner.templates import PLAIN_RICE_TAG

    ids = sorted({i for i in dish_ids if i is not None})
    if not ids:
        return {}
    tags: dict[int, list[str]] = {}
    names: dict[int, str] = {}
    for dish_id, dish_tags, dish_name in await session.execute(
        select(Dish.id, Dish.tags, Dish.name_ko).where(Dish.id.in_(ids))
    ):
        tags[dish_id], names[dish_id] = dish_tags, dish_name
    rows: dict[int, list[tuple[int, str, float]]] = defaultdict(list)
    for dish_id, food_id, name, grams in await session.execute(
        select(DishIngredient.dish_id, Food.id, Food.name_ko, DishIngredient.grams_per_serving)
        .join(Food, Food.id == DishIngredient.food_id)
        .where(DishIngredient.dish_id.in_(ids))
    ):
        rows[dish_id].append((food_id, name, grams))
    food_ids = {f for rs in rows.values() for f, _, _ in rs}
    ones = dict(
        (
            await session.execute(
                select(FoodUnit.food_id, FoodUnit.grams).where(
                    FoodUnit.unit == "개", FoodUnit.food_id.in_(food_ids)
                )
            )
        ).all()
    )
    pieces = await _piece_sizes(session)
    out: dict[int, AmountInfo] = {}
    for dish_id in ids:
        rs = rows.get(dish_id, [])
        total = sum(g for _, _, g in rs) or 0.0
        piece = None
        piece_rows = [r for r in rs if r[0] in pieces and r[2] >= 0.4 * pieces[r[0]]]
        if piece_rows:
            fid, name, g = max(piece_rows, key=lambda r: r[2] / pieces[r[0]])
            piece = (buy_label(name), g, pieces[fid])
        count = None
        if piece is None and total > 0:
            fid, name, g = max(rs, key=lambda r: r[2])
            label = buy_label(name)
            fits_name = count_label_fits(names.get(dish_id, ""), label)
            if fid in ones and g >= COUNT_MAIN_SHARE * total and fits_name:
                count = (label, g, ones[fid])
        out[dish_id] = AmountInfo(
            plain_rice=PLAIN_RICE_TAG in (tags.get(dish_id) or []), piece=piece, count=count
        )
    return out
