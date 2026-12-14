from app.ingest import foods_csv as fc

HEADER = (
    "식품코드,식품명,식품대분류명,영양성분함량기준량,에너지(kcal),"
    "단백질(g),지방(g),탄수화물(g),당류(g),나트륨(mg),데이터기준일자\n"
)


def test_reads_cp949_and_handles_blank_tr_and_basis(tmp_path):
    path = tmp_path / "foods.csv"
    body = (
        HEADER
        + "R1,두부,두류,100g,84,9.6,4.6,1.4,Tr,5,2025-01-01\n"
        + "R2,계란,난류,100g,136,12.4,9,0.4,-,,2025-01-01\n"
        + "R3,들기름,유지류,200g,1800,0,200,0,,,2025-01-01\n"
    )
    path.write_bytes(body.encode("cp949"))
    rows = {r.mfds_code: r for r in fc.iter_food_rows(path)}

    tofu = rows["R1"]
    assert tofu.sugar_100g == 0.0  # Tr(미량)은 0
    assert tofu.aisle_code == "dairy_egg"
    assert "soybean" in tofu.allergens

    egg = rows["R2"]
    assert egg.sugar_100g is None and egg.sodium_mg_100g is None  # 빈 값은 NULL
    assert egg.aisle_code == "meat"
    assert "egg" in egg.allergens

    oil = rows["R3"]
    assert oil.kcal_100g == 900  # 200g 기준 → 100g당
    assert oil.is_pantry and oil.aisle_code == "sauce"


def test_resolve_columns_reports_missing():
    found, missing = fc.resolve_columns(["식품코드", "식품명", " 에너지 (kcal) "])
    assert found["kcal"] == " 에너지 (kcal) "
    assert set(missing) == {"protein", "fat", "carb"}
