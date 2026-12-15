"""DB에서 엔진이 쓸 메뉴 카탈로그를 읽어요 (status = reviewed만)."""

from collections import defaultdict
from collections.abc import Iterable
from dataclasses import dataclass

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.freezer import is_freezable
from app.models import Aisle, DishIngredient, Food, FoodAllergen, FoodUnit, PurchaseUnit
from app.models import Dish as DishRow
from app.planner.shopping import BuyUnit, FoodInfo
from app.planner.types import Dish, Macros


@dataclass
class ShoppingRefs:
    ingredients: dict[int, list[tuple[int, float]]]
    foods: dict[int, FoodInfo]
    purchase_units: dict[int, list[BuyUnit]]
    count_units: dict[int, float]
    aisle_order: dict[str, int]


async def load_catalog(session: AsyncSession) -> list[Dish]:
    """식단에 쓸 수 있는 메뉴 (status = reviewed)."""
    return await _load(session, DishRow.status == "reviewed")


async def load_dishes(session: AsyncSession, ids: Iterable[int]) -> dict[int, Dish]:
    """저장된 식단의 메뉴를 id로 읽어요 (상태와 관계없이)."""
    ids = list(set(ids))
    if not ids:
        return {}
    return {d.id: d for d in await _load(session, DishRow.id.in_(ids))}


async def _load(session: AsyncSession, where) -> list[Dish]:
    rows = (await session.execute(select(DishRow).where(where))).scalars().all()
    ids = [r.id for r in rows]
    foods: dict[int, set[int]] = defaultdict(set)
    for dish_id, food_id in await session.execute(
        select(DishIngredient.dish_id, DishIngredient.food_id).where(
            DishIngredient.dish_id.in_(ids)
        )
    ):
        foods[dish_id].add(food_id)
    allergens: dict[int, set[str]] = defaultdict(set)
    for dish_id, code in await session.execute(
        select(DishIngredient.dish_id, FoodAllergen.allergen_code)
        .join(FoodAllergen, FoodAllergen.food_id == DishIngredient.food_id)
        .where(DishIngredient.dish_id.in_(ids))
    ):
        allergens[dish_id].add(code)
    ingredients: dict[int, list[tuple[str, float]]] = defaultdict(list)
    for dish_id, name, grams in await session.execute(
        select(DishIngredient.dish_id, Food.name_ko, DishIngredient.grams_per_serving)
        .join(Food, Food.id == DishIngredient.food_id)
        .where(DishIngredient.dish_id.in_(ids))
    ):
        ingredients[dish_id].append((name, grams))
    main_foods: dict[int, list[str]] = defaultdict(list)
    for dish_id, name in await session.execute(
        select(DishIngredient.dish_id, Food.name_ko)
        .join(Food, Food.id == DishIngredient.food_id)
        .where(
            DishIngredient.dish_id.in_(ids),
            DishIngredient.in_nutrition.is_(True),
            Food.is_pantry.is_(False),
        )
        .order_by(DishIngredient.dish_id, DishIngredient.grams_per_serving.desc())
    ):
        short = name.split("_")[0]
        if short != "물" and short not in main_foods[dish_id] and len(main_foods[dish_id]) < 3:
            main_foods[dish_id].append(short)
    return [
        Dish(
            id=r.id,
            name=r.name_ko,
            slot_role=r.slot_role or "",
            per_serving=Macros(r.kcal or 0.0, r.protein_g or 0.0, r.carb_g or 0.0, r.fat_g or 0.0),
            portion_min=r.portion_min or 0.5,
            portion_max=r.portion_max or 1.5,
            cuisine=r.cuisine,
            food_ids=frozenset(foods[r.id]),
            allergens=frozenset(allergens[r.id]),
            tags=frozenset(r.tags or []),
            main_foods=tuple(main_foods[r.id]),
            serving_g=r.serving_g,
            freezable=is_freezable(r.name_ko, ingredients[r.id], r.tags or []),
        )
        for r in rows
        if r.slot_role and r.kcal
    ]


async def load_shopping_refs(session: AsyncSession, dish_ids: Iterable[int]) -> ShoppingRefs:
    """장보기 목록에 필요한 것: 메뉴 재료(영양 계산에서 뺀 재료 포함), 재료 정보, 살 단위."""
    ids = list(set(dish_ids))
    ingredients: dict[int, list[tuple[int, float]]] = defaultdict(list)
    for dish_id, food_id, grams in await session.execute(
        select(
            DishIngredient.dish_id, DishIngredient.food_id, DishIngredient.grams_per_serving
        ).where(DishIngredient.dish_id.in_(ids))
    ):
        ingredients[dish_id].append((food_id, grams))
    food_ids = {fid for rows in ingredients.values() for fid, _ in rows}
    foods = {
        f.id: FoodInfo(id=f.id, name=f.name_ko, aisle_code=f.aisle_code, is_pantry=f.is_pantry)
        for f in (await session.execute(select(Food).where(Food.id.in_(food_ids)))).scalars()
    }
    purchase: dict[int, list[BuyUnit]] = defaultdict(list)
    for pu in (
        await session.execute(
            select(PurchaseUnit)
            .where(PurchaseUnit.food_id.in_(food_ids))
            .order_by(PurchaseUnit.sort)
        )
    ).scalars():
        purchase[pu.food_id].append(BuyUnit(label=pu.label, grams=pu.grams))
    count_units = {
        fu.food_id: fu.grams
        for fu in (
            await session.execute(
                select(FoodUnit).where(FoodUnit.food_id.in_(food_ids), FoodUnit.unit == "개")
            )
        ).scalars()
    }
    aisle_order = {a.code: a.sort for a in (await session.execute(select(Aisle))).scalars()}
    return ShoppingRefs(dict(ingredients), foods, dict(purchase), count_units, aisle_order)
