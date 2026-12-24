"""catalog_seed sync: 새 메뉴 더하기, 검수 끝난 메뉴의 상태·태그·재료 바꾸기, 되돌리지 않기."""

from sqlalchemy import select

from app.models import Dish, DishIngredient, Food, FoodAllergen, PurchaseUnit
from scripts.catalog_seed import _sync


def _dish(seed_id, ref, status="reviewed", tags=(), kcal=100.0):
    return {
        "id": seed_id,
        "name_ko": f"시험 메뉴 {ref}",
        "slot_role": "side",
        "cuisine": "korean",
        "serving_g": 100.0,
        "kcal": kcal,
        "protein_g": 5.0,
        "carb_g": 10.0,
        "fat_g": 3.0,
        "ref_kcal": None,
        "ref_protein_g": None,
        "ref_carb_g": None,
        "ref_fat_g": None,
        "ref_sodium_mg": None,
        "portion_min": 0.5,
        "portion_max": 1.5,
        "tags": list(tags),
        "prep_minutes": 10,
        "status": status,
        "source": "own",
        "source_ref": f"test-sync-{ref}",
        "image_url": None,
        "review_note": None,
        "unmatched_parts": [],
        "updated_at": "2026-01-01T00:00:00+00:00",
    }


def _ing(seed_id, dish_id, food_id, grams):
    return {
        "id": seed_id,
        "dish_id": dish_id,
        "food_id": food_id,
        "grams_per_serving": grams,
        "optional": False,
        "raw_text": None,
        "in_nutrition": True,
    }


async def _setup(db_session):
    food = Food(name_ko="시험재료_싱크", source="own")
    db_session.add(food)
    await db_session.flush()
    foods = [{"id": food.id, "name_ko": food.name_ko}]
    return food.id, foods


def _seed(foods, dishes, ings):
    return {"foods": foods, "dishes": dishes, "dish_ingredients": ings, "recipe_steps": []}


async def _get(db_session, ref):
    return await db_session.scalar(select(Dish).where(Dish.source_ref == f"test-sync-{ref}"))


async def test_sync_adds_then_is_idempotent(db_session):
    food_id, foods = await _setup(db_session)
    seed = _seed(foods, [_dish(9_000_001, "a")], [_ing(1, 9_000_001, food_id, 100.0)])
    report = await _sync(db_session, seed)
    assert report["added"] == ["시험 메뉴 a"]
    again = await _sync(db_session, seed)
    assert again == {"added": [], "updated": [], "skipped": [], "units": [], "allergens": []}


async def test_sync_updates_reviewed_dish_status_tags_and_ingredients(db_session):
    food_id, foods = await _setup(db_session)
    await _sync(
        db_session, _seed(foods, [_dish(9_000_002, "b")], [_ing(1, 9_000_002, food_id, 100.0)])
    )
    before = await _get(db_session, "b")
    dish_id = before.id

    hidden = _dish(9_000_002, "b", status="hidden", tags=["낯선메뉴"], kcal=120.0)
    seed = _seed(foods, [hidden], [_ing(1, 9_000_002, food_id, 120.0)])
    report = await _sync(db_session, seed)
    assert report["updated"] == ["시험 메뉴 b"]

    db_session.expire_all()
    after = await _get(db_session, "b")
    assert after.id == dish_id  # id가 그대로라 식단 기록이 이어져요
    assert after.status == "hidden"
    assert after.tags == ["낯선메뉴"]
    assert after.kcal == 120.0
    grams = await db_session.scalars(
        select(DishIngredient.grams_per_serving).where(DishIngredient.dish_id == dish_id)
    )
    assert list(grams) == [120.0]
    assert (await _sync(db_session, seed))["updated"] == []


async def test_sync_updates_recipe_steps(db_session):
    """만드는 순서만 바뀌어도 반영하고, 같으면 다시 바꾸지 않아요."""
    from app.models import RecipeStep

    food_id, foods = await _setup(db_session)
    seed = _seed(foods, [_dish(9_000_005, "s")], [_ing(1, 9_000_005, food_id, 100.0)])
    await _sync(db_session, seed)
    seed["recipe_steps"] = [
        {"dish_id": 9_000_005, "step_no": 1, "text": "굽기", "image_url": None},
    ]
    assert (await _sync(db_session, seed))["updated"] == ["시험 메뉴 s"]
    dish = await _get(db_session, "s")
    texts = await db_session.scalars(select(RecipeStep.text).where(RecipeStep.dish_id == dish.id))
    assert list(texts) == ["굽기"]
    assert (await _sync(db_session, seed))["updated"] == []


async def test_sync_never_downgrades_reviewed_to_draft(db_session):
    food_id, foods = await _setup(db_session)
    await _sync(
        db_session, _seed(foods, [_dish(9_000_003, "c")], [_ing(1, 9_000_003, food_id, 100.0)])
    )
    draft = _dish(9_000_003, "c", status="draft", kcal=999.0)
    report = await _sync(db_session, _seed(foods, [draft], [_ing(1, 9_000_003, food_id, 50.0)]))
    assert report["updated"] == []
    db_session.expire_all()
    dish = await _get(db_session, "c")
    assert dish.status == "reviewed"
    assert dish.kcal == 100.0


async def test_sync_replaces_purchase_units_by_food_name(db_session):
    food_id, foods = await _setup(db_session)
    db_session.add(PurchaseUnit(food_id=food_id, label="옛 단위", grams=50.0, sort=0))
    await db_session.flush()
    # 씨앗 파일의 재료 id는 DB와 달라도 이름으로 맞춰요
    seed_foods = [{"id": 123_456, "name_ko": foods[0]["name_ko"]}]
    seed = _seed(seed_foods, [], [])
    seed["purchase_units"] = [
        {"id": 1, "food_id": 123_456, "label": "1봉(200g)", "grams": 200.0, "sort": 0},
        {"id": 2, "food_id": 123_456, "label": "1봉(400g)", "grams": 400.0, "sort": 1},
    ]
    report = await _sync(db_session, seed)
    assert report["units"] == [foods[0]["name_ko"]]
    labels = await db_session.scalars(
        select(PurchaseUnit.label)
        .where(PurchaseUnit.food_id == food_id)
        .order_by(PurchaseUnit.sort)
    )
    assert list(labels) == ["1봉(200g)", "1봉(400g)"]
    assert (await _sync(db_session, seed))["units"] == []


async def test_sync_adds_missing_allergens_but_never_removes(db_session):
    food_id, foods = await _setup(db_session)
    db_session.add(FoodAllergen(food_id=food_id, allergen_code="milk"))
    await db_session.flush()
    seed_foods = [{"id": 123_456, "name_ko": foods[0]["name_ko"]}]
    seed = _seed(seed_foods, [], [])
    seed["food_allergens"] = [{"food_id": 123_456, "allergen_code": "shrimp"}]
    report = await _sync(db_session, seed)
    assert report["allergens"] == [foods[0]["name_ko"]]
    codes = await db_session.scalars(
        select(FoodAllergen.allergen_code).where(FoodAllergen.food_id == food_id)
    )
    assert set(codes) == {"milk", "shrimp"}
    assert (await _sync(db_session, seed))["allergens"] == []
