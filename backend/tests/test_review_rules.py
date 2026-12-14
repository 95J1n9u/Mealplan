from app.allergens import ALLERGEN_KEYWORDS, ALLERGENS, guess_allergens
from app.ingest.review import DishReviewInput, check_dish
from app.nutrition import FoodPer100, sum_ingredients

GOOD = dict(
    slot_role="main",
    serving_g=200.0,
    portion_min=0.5,
    portion_max=1.5,
    kcal=300.0,
    ref_kcal=320.0,
    review_note=None,
    ingredient_count=3,
    unmatched_parts=[],
    missing_nutrient_foods=0,
)


def test_good_dish_passes():
    assert check_dish(DishReviewInput(**GOOD)) == []


def test_kcal_off_by_more_than_25pct_needs_note():
    d = DishReviewInput(**{**GOOD, "kcal": 500.0})
    assert any("사유 메모" in p for p in check_dish(d))
    assert (
        check_dish(DishReviewInput(**{**GOOD, "kcal": 500.0, "review_note": "기름 양 보정"})) == []
    )


def test_unmatched_and_missing_role_block_review():
    problems = check_dish(
        DishReviewInput(**{**GOOD, "unmatched_parts": ["소금 약간"], "slot_role": None})
    )
    assert len(problems) == 2


def test_nutrition_sum_is_from_per_100g_values():
    tofu = FoodPer100(1, kcal=84, protein=9.6, carb=1.4, fat=4.6)
    rice = FoodPer100(2, kcal=None, protein=2.5, carb=30, fat=0.3)
    totals = sum_ingredients([(tofu, 150), (rice, 200)])
    assert totals.kcal == 126.0
    assert totals.protein_g == 19.4
    assert totals.grams == 350
    assert totals.missing_food_ids == {2}


def test_allergen_keywords_use_known_codes():
    assert set(ALLERGEN_KEYWORDS) <= set(ALLERGENS)
    assert guess_allergens("간장, 양조") >= {"soybean", "wheat"}
    assert guess_allergens("돼지고기, 삼겹살") == {"pork"}
    assert guess_allergens("오이, 생것") == set()
