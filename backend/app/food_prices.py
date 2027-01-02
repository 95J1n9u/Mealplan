"""재료 값(100g에 몇 원)으로 장보기 금액과 한 끼 재료비를 어림해요.

값은 공공데이터(한국소비자원 생필품 가격, 한국농수산식품유통공사 소매가격,
축산물품질평가원 고기 부위별 가격)의 가운데 값이에요
(app/food_prices.csv, 만드는 법은 scripts/build_food_prices.py). 식단을 고르는 데는 쓰지 않아요.

모르는 값은 지어내지 않아요. 값을 모르는 재료가 적으면 그 재료 이름을 함께 알려 주고
("부추 빼고"), 많으면 금액을 아예 보여 주지 않아요.
"""

import csv
from collections.abc import Iterable
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

CSV_PATH = Path(__file__).with_name("food_prices.csv")

FREE = frozenset({"물", "얼음"})
# 이만큼도 안 쓰는 재료는 값을 몰라도 따로 알리지 않아요 (양념 한두 숟갈, 고명)
SMALL_G = 10.0
# 값을 모르는 재료가 무게로 이보다 많으면 금액을 보여 주지 않아요
MAX_UNKNOWN_SHARE = 0.25


@lru_cache
def food_prices() -> dict[str, float]:
    """장보기 이름(display.buy_label) → 100g에 몇 원"""
    with CSV_PATH.open(encoding="utf-8", newline="") as f:
        return {r["label"]: float(r["won_100g"]) for r in csv.DictReader(f)}


@dataclass(frozen=True)
class Cost:
    won: int
    # 값을 몰라서 뺀 재료 (많이 쓰는 것부터)
    missing: tuple[str, ...] = ()


def round_won(won: float) -> int:
    """어림값이라 100원 단위로"""
    return int(round(won / 100)) * 100


def cost_of(uses: Iterable[tuple[str, float]]) -> Cost | None:
    """(장보기 이름, 그램)들의 값. 모르는 재료가 너무 많으면 None."""
    prices = food_prices()
    won = known = unknown = 0.0
    missing: dict[str, float] = {}
    for label, grams in uses:
        if label in FREE or grams <= 0:
            continue
        price = prices.get(label)
        if price is not None:
            won += price * grams / 100
            known += grams
        else:
            unknown += grams
            missing[label] = missing.get(label, 0.0) + grams
    if not known or unknown > (known + unknown) * MAX_UNKNOWN_SHARE:
        return None
    big = [(g, n) for n, g in missing.items() if g >= SMALL_G]
    return Cost(round_won(won), tuple(n for _, n in sorted(big, reverse=True)))


def buying_cost(buys: Iterable[tuple[str, float]]) -> Cost | None:
    """장보기에서 (장보기 이름, 사는 그램)들의 값. 값을 아는 줄이 절반이 안 되면 None."""
    prices = food_prices()
    won, known, missing = 0.0, 0, []
    for label, grams in buys:
        if label in FREE:
            continue
        if label in prices:
            won += prices[label] * grams / 100
            known += 1
        else:
            missing.append(label)
    if known <= len(missing):
        return None
    return Cost(round_won(won), tuple(missing))


async def dish_uses(session, dish_ids: Iterable[int | None]) -> dict[int, list[tuple[str, float]]]:
    """메뉴 id → 1인분에 쓰는 (장보기 이름, 그램)"""
    from sqlalchemy import select

    from app.display import buy_label
    from app.models import DishIngredient, Food

    ids = {i for i in dish_ids if i is not None}
    out: dict[int, list[tuple[str, float]]] = {i: [] for i in ids}
    if ids:
        for dish_id, name, grams in await session.execute(
            select(DishIngredient.dish_id, Food.name_ko, DishIngredient.grams_per_serving)
            .join(Food, Food.id == DishIngredient.food_id)
            .where(DishIngredient.dish_id.in_(ids))
        ):
            out[dish_id].append((buy_label(name), grams or 0.0))
    return out
