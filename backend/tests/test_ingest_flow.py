"""가져오기 → 파싱 → 검수 시트 → 반영 흐름 (실제 PostgreSQL)."""

import csv

from sqlalchemy import select

from app.ingest.foods_csv import FoodRow
from app.ingest.loaders import (
    apply_review,
    export_review,
    import_reference,
    m1_status,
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
