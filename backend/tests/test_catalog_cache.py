"""메뉴 카탈로그를 기억해 두고 쓰기 (planner/catalog.load_catalog). 바뀐 내용은 바로 보여야 해요."""

import re

from sqlalchemy import event

import app.planner.catalog as cat
from app.models import Dish, DishIngredient, Food, FoodAllergen


async def _add_dish(session) -> tuple[Food, Dish]:
    food = Food(name_ko="시험재료_기억", source="own")
    dish = Dish(
        name_ko="기억 시험 볶음",
        source="own",
        cuisine="korean",
        slot_role="side",
        status="reviewed",
        kcal=100.0,
        protein_g=5.0,
        carb_g=10.0,
        fat_g=4.0,
    )
    session.add_all([food, dish])
    await session.flush()
    session.add(
        DishIngredient(dish_id=dish.id, food_id=food.id, grams_per_serving=80, in_nutrition=True)
    )
    await session.flush()
    return food, dish


async def test_catalog_is_remembered_until_it_changes(db_session):
    food, dish = await _add_dish(db_session)

    async def find():
        return next((d for d in await cat.load_catalog(db_session) if d.id == dish.id), None)

    first = await find()
    assert first is not None and not first.allergens
    assert await find() is first  # 안 바뀌었으면 다시 읽지 않아요
    # 알레르기 표시가 붙으면 바로 보여요
    db_session.add(FoodAllergen(food_id=food.id, allergen_code="milk"))
    await db_session.flush()
    assert (await find()).allergens == {"milk"}
    # 숨기면 바로 빠져요
    dish.status = "draft"
    await db_session.flush()
    assert await find() is None


async def test_changing_the_list_does_not_touch_the_memory(db_session):
    _, dish = await _add_dish(db_session)
    (await cat.load_catalog(db_session)).clear()
    assert dish.id in {d.id for d in await cat.load_catalog(db_session)}


async def test_stamp_covers_every_table_the_catalog_reads(db_session, monkeypatch):
    """카탈로그가 읽는 표가 늘었는데 지문에 안 넣으면, 그 표가 바뀌어도 옛 메뉴를 써요."""
    await _add_dish(db_session)
    seen: set[str] = set()
    engine = db_session.bind.engine.sync_engine

    def note(conn, cursor, statement, *_):
        seen.update(re.findall(r"(?:FROM|JOIN) (\w+)", statement))

    monkeypatch.setattr(cat, "_cached", None)
    event.listen(engine, "before_cursor_execute", note)
    try:
        await cat._load(db_session, Dish.status == "reviewed")
    finally:
        event.remove(engine, "before_cursor_execute", note)
    assert seen and seen <= set(cat.CATALOG_TABLES)
