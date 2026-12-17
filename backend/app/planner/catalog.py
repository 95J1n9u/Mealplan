"""DB에서 엔진이 쓸 메뉴 카탈로그를 읽어요 (status = reviewed만)."""

from collections import defaultdict
from collections.abc import Iterable
from dataclasses import dataclass, field, replace

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.cook_effort import cook_effort
from app.display import buy_label
from app.eaten_weight import eaten_grams, is_liquid_dish
from app.familiar import is_unusual
from app.freezer import is_freezable
from app.meal_fit import breakfast_ok, lunchbox_ok
from app.models import (
    Aisle,
    DishIngredient,
    Food,
    FoodAllergen,
    FoodUnit,
    PurchaseUnit,
    RecipeStep,
)
from app.models import Dish as DishRow
from app.planner.shopping import SKIP_FOOD_NAMES, BuyUnit, FoodInfo
from app.planner.templates import PLAIN_RICE_TAG, rice_portion_choices
from app.planner.types import BuyAmount, Dish, Macros
from app.shelf_life import shelf_life


@dataclass
class ShoppingRefs:
    ingredients: dict[int, list[tuple[int, float]]]
    foods: dict[int, FoodInfo]
    purchase_units: dict[int, list[BuyUnit]]
    count_units: dict[int, float]
    aisle_order: dict[str, int]
    # 재료 id → 장보기 이름이 같은 재료 중 대표 id. 같은 이름의 재료는 대표 한 줄로 합쳐요.
    canonical: dict[int, int] = field(default_factory=dict)
    # 기본 밥 메뉴 id → (즉석밥 재료 id, 1인분 g).
    # 잡곡밥도 쌀·잡곡을 따로 사지 않고 즉석밥으로 사요.
    whole: dict[int, tuple[int, float]] = field(default_factory=dict)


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
    buy_keys: dict[int, set[str]] = defaultdict(set)
    buy_grams: dict[int, dict[str, float]] = defaultdict(lambda: defaultdict(float))
    buy_pack: dict[int, dict[str, float]] = defaultdict(dict)
    buy_keep: dict[int, dict[str, int]] = defaultdict(dict)
    buy_long: dict[int, dict[str, bool]] = defaultdict(dict)
    packs = await _smallest_packs(session)
    for dish_id, food_id, name, grams, pantry, aisle in await session.execute(
        select(
            DishIngredient.dish_id,
            Food.id,
            Food.name_ko,
            DishIngredient.grams_per_serving,
            Food.is_pantry,
            Food.aisle_code,
        )
        .join(Food, Food.id == DishIngredient.food_id)
        .where(DishIngredient.dish_id.in_(ids))
    ):
        ingredients[dish_id].append((name, grams))
        label = buy_label(name)
        if not pantry and label not in SKIP_FOOD_NAMES:
            buy_keys[dish_id].add(label)
            buy_grams[dish_id][label] += grams or 0.0
            if food_id in packs:
                old = buy_pack[dish_id].get(label)
                buy_pack[dish_id][label] = min(old, packs[food_id]) if old else packs[food_id]
            life = shelf_life(name, aisle)
            keep = life.usable_days
            buy_keep[dish_id][label] = min(keep, buy_keep[dish_id].get(label, keep))
            buy_long[dish_id][label] = life.long_keep and buy_long[dish_id].get(label, True)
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
    steps: dict[int, list[str]] = defaultdict(list)
    for dish_id, step_text in await session.execute(
        select(RecipeStep.dish_id, RecipeStep.text)
        .where(RecipeStep.dish_id.in_(ids))
        .order_by(RecipeStep.dish_id, RecipeStep.step_no)
    ):
        steps[dish_id].append(step_text)
    dishes = [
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
            serving_g=eaten_grams(r.name_ko, r.slot_role or "", r.serving_g, ingredients[r.id]),
            liquid=is_liquid_dish(r.name_ko, r.slot_role or ""),
            buy_keys=frozenset(buy_keys[r.id]),
            buy_amounts=tuple(
                BuyAmount(k, g, buy_pack[r.id].get(k), buy_keep[r.id][k], buy_long[r.id][k])
                for k, g in sorted(buy_grams[r.id].items())
            ),
            freezable=is_freezable(r.name_ko, ingredients[r.id], r.tags or []),
            breakfast_ok=breakfast_ok(r.name_ko, r.kcal, r.fat_g, r.tags or []),
            lunchbox_ok=lunchbox_ok(r.name_ko, r.slot_role or "", r.tags or []),
            effort=cook_effort(
                r.name_ko,
                buy_count=len(buy_keys[r.id]),
                steps=steps[r.id],
                prep_minutes=r.prep_minutes,
                tags=r.tags or [],
            ),
            unusual=is_unusual(r.name_ko, r.slot_role or "", r.source, r.tags or []),
        )
        for r in rows
        if r.slot_role and r.kcal
    ]
    # 기본 밥은 즉석밥 크기(130g·210g·300g)로만 먹어요
    return [
        replace(d, portion_choices=rice_portion_choices(d.tags, d.serving_g))
        if rice_portion_choices(d.tags, d.serving_g)
        else d
        for d in dishes
    ]


async def _smallest_packs(session: AsyncSession) -> dict[int, float]:
    """재료 id → 가장 작은 판매 단위(g). 판매 단위가 없으면 1개 무게, 둘 다 없으면 빠져요."""
    packs = {
        fid: grams
        for fid, grams in await session.execute(
            select(FoodUnit.food_id, FoodUnit.grams).where(FoodUnit.unit == "개")
        )
    }
    for fid, grams in await session.execute(
        select(PurchaseUnit.food_id, func.min(PurchaseUnit.grams)).group_by(PurchaseUnit.food_id)
    ):
        packs[fid] = grams
    return packs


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
    whole = await _whole_rice(session, ids, ingredients)
    used = {fid for rows in ingredients.values() for fid, _ in rows}
    canonical = await canonical_foods(session, used)
    food_ids = used | set(canonical.values())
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
    return ShoppingRefs(
        dict(ingredients), foods, dict(purchase), count_units, aisle_order, canonical, whole
    )


async def _whole_rice(
    session: AsyncSession, ids: list[int], ingredients: dict[int, list[tuple[int, float]]]
) -> dict[int, tuple[int, float]]:
    """기본 밥 메뉴는 가장 많이 든 밥 재료(쌀밥·현미밥)로 통째로 사요. 1인분 g은 재료 합이에요."""
    out: dict[int, tuple[int, float]] = {}
    for dish_id, tags in await session.execute(
        select(DishRow.id, DishRow.tags).where(DishRow.id.in_(ids))
    ):
        rows = ingredients.get(dish_id)
        if PLAIN_RICE_TAG not in (tags or []) or not rows:
            continue
        food_id = max(rows, key=lambda r: r[1])[0]
        out[dish_id] = (food_id, sum(g for _, g in rows))
    return out


async def canonical_foods(session: AsyncSession, food_ids: Iterable[int]) -> dict[int, int]:
    """재료마다 장보기 이름이 같은 재료 중 대표 id.

    살 단위가 있는 재료 먼저, 그다음 날것(생것: 달걀은 삶은 달걀이 아니라 생달걀로 사요),
    그다음 id가 작은 것.

    대표는 식단과 상관없이 DB 전체에서 정해서, 식단이 바뀌어도 같은 줄로 이어져요.
    """
    food_ids = set(food_ids)
    if not food_ids:
        return {}
    rows = (await session.execute(select(Food.id, Food.name_ko))).all()
    with_units = set((await session.execute(select(PurchaseUnit.food_id).distinct())).scalars())
    best: dict[str, tuple[bool, bool, int]] = {}
    label_of: dict[int, str] = {}
    for fid, name in rows:
        label = label_of[fid] = buy_label(name)
        key = (fid not in with_units, "생것" not in name, fid)
        if label not in best or key < best[label]:
            best[label] = key
    return {fid: best[label_of[fid]][-1] for fid in food_ids if fid in label_of}
