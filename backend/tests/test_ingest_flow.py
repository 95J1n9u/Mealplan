"""가져오기 → 파싱 → 검수 시트 → 반영 흐름 (실제 PostgreSQL)."""

import csv

from sqlalchemy import select

from app.ingest.foods_csv import FoodRow
from app.ingest.loaders import (
    apply_review,
    export_review,
    import_own_dishes,
    import_reference,
    m1_status,
    parse_mafra_recipes,
    parse_recipes,
    upsert_foods,
)
from app.models import Dish, DishIngredient, FoodAllergen, RecipeStep


def food(code, name, group, kcal, p, c, f, allergens=()):
    return FoodRow(
        mfds_code=code,
        name_ko=name,
        food_group=group,
        aisle_code="etc",
        is_pantry=False,
        kcal_100g=kcal,
        protein_100g=p,
        carb_100g=c,
        fat_100g=f,
        sugar_100g=None,
        sodium_mg_100g=None,
        allergens=set(allergens),
        base_date=None,
    )


RECIPE = {
    "RCP_SEQ": "TEST-1",
    "RCP_NM": "두부양파볶음(테스트)",
    "RCP_PAT2": "반찬",
    "INFO_WGT": "",
    "INFO_ENG": "190",
    "INFO_PRO": "15",
    "INFO_CAR": "10",
    "INFO_FAT": "9",
    "INFO_NA": "300",
    "HASH_TAG": "두부",
    "RCP_PARTS_DTLS": (
        "●주재료 : 테두부 150g, 테양파 1/2개\n●양념 : 테스트간장 1작은술(5ml), 소금 약간"
    ),
    "MANUAL01": "1. 두부를 썬다.a",
    "MANUAL02": "2. 볶는다.b",
}


def write_csv(path, header, rows):
    with path.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)


async def test_import_parse_review_flow(db_session, tmp_path):
    s = db_session
    await upsert_foods(
        s,
        [
            food("T-TOFU", "테스트두부", "두류", 84, 9.6, 1.4, 4.6, {"soybean"}),
            food("T-ONION", "테스트양파, 생것", "채소류", 40, 1.0, 9.0, 0.1),
            food("T-SOY", "테스트간장", "조미료류", 60, 6.0, 8.0, 0.0, {"soybean", "wheat"}),
        ],
        "test",
    )
    # 자체 자료: 양파 1개 = 200g, 동의어 '테두부' → '테스트두부'
    write_csv(
        tmp_path / "food_units.csv",
        ["name_ko", "unit", "grams"],
        [["테스트양파, 생것", "개", "200"]],
    )
    ref = await import_reference(s, tmp_path)
    assert ref.food_units == 1 and not ref.errors

    report = await parse_recipes(
        s, [RECIPE], aliases={"테두부": "테스트두부", "테양파": "테스트양파, 생것"}
    )
    assert report.dishes == 1
    assert [u["raw"] for u in report.unmatched] == ["소금 약간"]

    dish = (await s.execute(select(Dish).where(Dish.source_ref == "TEST-1"))).scalar_one()
    assert dish.status == "draft"
    assert dish.unmatched_parts == ["소금 약간"]
    # 150g 두부 + 100g 양파 + 5g 간장: 영양은 foods 100g당 값으로만 계산
    assert dish.kcal == round(84 * 1.5 + 40 * 1.0 + 60 * 0.05, 1)
    assert dish.serving_g == 255
    assert dish.slot_role == "main"  # 단백질 열량 비율 25% 이상인 반찬
    steps = (await s.execute(select(RecipeStep.text).where(RecipeStep.dish_id == dish.id))).all()
    assert [t for (t,) in steps] == ["두부를 썬다.", "볶는다."]

    # 검수 시트 내보내기
    dish_csv, ing_csv, n = await export_review(s, tmp_path / "review", ["draft"], "t")
    assert n >= 1
    with dish_csv.open(encoding="utf-8-sig") as f:
        rows = [r for r in csv.DictReader(f) if r["source_ref"] == "TEST-1"]
    assert "soybean" in rows[0]["allergens"] and "wheat" in rows[0]["allergens"]

    # 아직 소금이 연결 안 돼서 reviewed가 되면 안 돼요.
    row = {**rows[0], "status": "reviewed", "portion_min": "0.5", "portion_max": "1.5"}
    write_csv(tmp_path / "d.csv", list(row), [list(row.values())])
    result = await apply_review(s, tmp_path / "d.csv", None)
    assert result.reviewed == 0 and result.kept_draft
    assert dish.status == "draft"

    # 재료 시트에서 소금 줄을 지우면(필요 없는 재료) reviewed가 돼요.
    with ing_csv.open(encoding="utf-8-sig") as f:
        ing_rows = [r for r in csv.DictReader(f) if r["dish_id"] == str(dish.id) and r["food_id"]]
    write_csv(tmp_path / "i.csv", list(ing_rows[0]), [list(r.values()) for r in ing_rows])
    result = await apply_review(s, tmp_path / "d.csv", tmp_path / "i.csv")
    assert result.reviewed == 1, result.kept_draft
    await s.refresh(dish)
    assert dish.status == "reviewed" and dish.unmatched_parts == []

    # 다시 파싱해도 reviewed 메뉴는 그대로
    again = await parse_recipes(s, [RECIPE], aliases={})
    assert again.skipped_not_draft == 1
    count = await s.scalar(
        select(DishIngredient.id).where(DishIngredient.dish_id == dish.id).limit(1)
    )
    assert count is not None

    status = await m1_status(s)
    assert status["reviewed"] >= 1

    allergens = (
        (
            await s.execute(
                select(FoodAllergen.allergen_code)
                .join(DishIngredient, DishIngredient.food_id == FoodAllergen.food_id)
                .where(DishIngredient.dish_id == dish.id)
            )
        )
        .scalars()
        .all()
    )
    assert {"soybean", "wheat"} <= set(allergens)


async def test_import_own_dishes(db_session):
    s = db_session
    await upsert_foods(
        s,
        [
            food("T-OWN-TOFU", "테스트두부2", "두류", 84, 9.6, 1.4, 4.6, {"soybean"}),
            food("T-OWN-RICE", "테스트밥", "곡류", 150, 2.5, 33.0, 0.3),
        ],
        "test",
    )
    dishes = [
        {"key": "t-mapo", "name_ko": "테스트 마파두부덮밥", "cuisine": "chinese",
         "slot_role": "one_dish", "tags": "고단백|덮밥"},
        {"key": "t-bad", "name_ko": "테스트 없는재료", "slot_role": "main"},
    ]  # fmt: skip
    ings = [
        {"key": "t-mapo", "food_name": "테스트두부2", "grams": "150"},
        {"key": "t-mapo", "food_name": "테스트밥", "grams": "200"},
        {"key": "t-bad", "food_name": "없는재료", "grams": "10"},
    ]
    report = await import_own_dishes(s, dishes, ings)
    assert (report.created, report.unknown) == (2, ["t-bad: 없는재료"])

    mapo = await s.scalar(select(Dish).where(Dish.source == "own", Dish.source_ref == "t-mapo"))
    assert mapo.status == "draft" and mapo.cuisine == "chinese" and mapo.tags == ["고단백", "덮밥"]
    assert mapo.serving_g == 350 and mapo.kcal == round(84 * 1.5 + 150 * 2, 1)
    bad = await s.scalar(select(Dish).where(Dish.source_ref == "t-bad"))
    assert bad.unmatched_parts == ["없는재료 10"]

    # reviewed가 된 메뉴는 다시 넣어도 덮어쓰지 않아요
    mapo.status = "reviewed"
    again = await import_own_dishes(s, dishes, ings)
    assert (again.created, again.updated, again.skipped_not_draft) == (0, 1, 1)


async def test_apply_review_finds_dish_by_source_ref(db_session, tmp_path):
    """다른 DB에서 만든 검수 시트(dish_id가 다름)도 source_ref로 같은 메뉴를 찾아 반영해요."""
    s = db_session
    await upsert_foods(s, [food("T-REF-RICE", "테스트밥2", "곡류", 150, 2.5, 33.0, 0.3)], "test")
    dishes = [{"key": "t-rice", "name_ko": "테스트 흰밥2", "slot_role": "staple"}]
    ings = [{"key": "t-rice", "food_name": "테스트밥2", "grams": "200"}]
    await import_own_dishes(s, dishes, ings)
    rice = await s.scalar(select(Dish).where(Dish.source_ref == "t-rice"))
    other_id = rice.id + 100000  # 시트를 만든 DB의 id
    head = ["dish_id", "name_ko", "status", "slot_role", "cuisine", "serving_g", "portion_min",
            "portion_max", "prep_minutes", "tags", "review_note", "source_ref"]  # fmt: skip
    write_csv(
        tmp_path / "d.csv",
        head,
        [[str(other_id), "테스트 흰밥2", "reviewed", "staple", "korean", "210",
          "0.5", "2.0", "1", "밥,기본밥", "검수", "t-rice"]],
    )  # fmt: skip
    ing_head = ["dish_id", "dish_name", "food_id", "food_name", "grams_per_serving", "optional",
                "in_nutrition", "raw_text"]  # fmt: skip
    write_csv(
        tmp_path / "i.csv",
        ing_head,
        [[str(other_id), "테스트 흰밥2", "", "테스트밥2", "210", "", "1", "밥 210g"]],
    )
    result = await apply_review(s, tmp_path / "d.csv", tmp_path / "i.csv")
    assert result.errors == [] and result.reviewed == 1, result.kept_draft
    await s.refresh(rice)
    assert rice.status == "reviewed" and rice.tags == ["밥", "기본밥"]
    assert rice.kcal == round(150 * 2.1, 1)


async def test_parse_mafra_recipes(db_session):
    s = db_session
    await upsert_foods(
        s,
        [
            food("T-MF-PORK", "테스트돼지고기", "육류", 200, 20.0, 0.0, 13.0),
            food("T-MF-ONION", "테스트양파2", "채소류", 40, 1.0, 9.0, 0.1),
        ],
        "test",
    )
    data = {
        "basic": [
            {"RECIPE_ID": 9901, "RECIPE_NM_KO": "테스트 돼지고기볶음", "NATION_NM": "중국",
             "TY_NM": "볶음", "QNT": "2인분", "CALORIE": "240Kcal", "COOKING_TIME": "20분"},
        ],
        "ingredients": [
            {"RECIPE_ID": 9901, "IRDNT_SN": 2, "IRDNT_NM": "테스트양파2", "IRDNT_CPCTY": "100g"},
            {"RECIPE_ID": 9901, "IRDNT_SN": 1, "IRDNT_NM": "테스트돼지고기", "IRDNT_CPCTY": "200g"},
        ],
    }  # fmt: skip
    report = await parse_mafra_recipes(s, data, aliases={})
    assert report.dishes == 1 and not report.unmatched
    dish = await s.scalar(select(Dish).where(Dish.source == "mafra", Dish.source_ref == "9901"))
    # 2인분이라 g을 반으로 나눠요: 돼지고기 100g + 양파 50g
    assert dish.serving_g == 150 and dish.kcal == 220
    assert (dish.cuisine, dish.slot_role, dish.ref_kcal, dish.prep_minutes) == (
        "chinese", "main", 240, 20,
    )  # fmt: skip


async def test_broth_ingredient_kept_for_shopping_but_not_nutrition(db_session, tmp_path):
    s = db_session
    await upsert_foods(
        s,
        [
            food("T-NN-ANCH", "테스트멸치_말린것", "어패류", 300, 60.0, 0.0, 5.0),
            food("T-NN-TOFU", "테스트두부", "두류", 90, 9.0, 2.0, 5.0),
        ],
        "test",
    )
    data = {
        "basic": [{"RECIPE_ID": 9902, "RECIPE_NM_KO": "테스트 된장국", "QNT": "1인분"}],
        "ingredients": [
            {"RECIPE_ID": 9902, "IRDNT_SN": 1, "IRDNT_NM": "테스트두부", "IRDNT_CPCTY": "100g"},
            {"RECIPE_ID": 9902, "IRDNT_SN": 2, "IRDNT_NM": "국물멸치", "IRDNT_CPCTY": "10g"},
        ],
    }  # fmt: skip
    report = await parse_mafra_recipes(
        s, data, aliases={"국물멸치": "테스트멸치_말린것"}, no_nutrition={"국물멸치"}
    )
    assert not report.unmatched
    dish = await s.scalar(select(Dish).where(Dish.source == "mafra", Dish.source_ref == "9902"))
    # 멸치는 재료(장보기·알레르기)에 남지만 열량·1인분 무게에는 안 들어가요.
    assert (dish.kcal, dish.serving_g) == (90, 100)
    ings = (await s.scalars(select(DishIngredient).where(DishIngredient.dish_id == dish.id))).all()
    assert sorted((i.grams_per_serving, i.in_nutrition) for i in ings) == [
        (10, False),
        (100, True),
    ]

    # 검수 시트로 내보내고 다시 반영해도 in_nutrition이 유지돼요.
    _, ing_path, _ = await export_review(s, tmp_path, ["draft"], "t")
    rows = [r for r in csv.DictReader(ing_path.open(encoding="utf-8-sig"))]
    rows = [r for r in rows if r["dish_id"] == str(dish.id)]
    assert {r["in_nutrition"] for r in rows} == {"0", "1"}
