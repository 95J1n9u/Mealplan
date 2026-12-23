from app.ingest.log_foods import iter_log_food_rows, parse_amount

HEADER = (
    "식품코드,식품명,대표식품명,식품대분류명,영양성분함량기준량,에너지(kcal),단백질(g),"
    "탄수화물(g),지방(g),당류(g),나트륨(mg),1회 섭취참고량,식품중량,제조사명,유통업체명"
)


def test_parse_amount_needs_unit():
    assert parse_amount("30g") == 30
    assert parse_amount("250ml(g)") == 250
    assert parse_amount("1,000g") == 1000
    assert parse_amount("1.5kg") == 1500
    assert parse_amount("1개") is None
    assert parse_amount("") is None


def test_rows_skip_missing_kcal_and_fill_maker(tmp_path):
    path = tmp_path / "p.csv"
    path.write_text(
        HEADER
        + "\nP1,닭가슴살 스테이크,육류가공품,식육가공품,100g,120,23.5,2,2.1,1,400,"
        + "100g,100g,해당없음,(주)가나\n"
        + "P2,이름만,,,100g,,,,,,,,,,\n",
        encoding="utf-8",
    )
    rows = list(iter_log_food_rows(path, "processed"))
    assert [r.code for r in rows] == ["P1"]
    row = rows[0]
    assert row.maker == "(주)가나"
    assert row.protein == 23.5 and row.serving_g == 100 and row.package_g == 100


def test_api_item_names_become_korean_headers():
    from scripts.download_foods import korean_headers

    columns = [
        {"columCode": "FOOD_CD", "columNm": "식품코드"},
        {"columCode": "ENERC", "columNm": "에너지(kcal)"},
    ]
    assert korean_headers(["foodCd", "enerc", "newField"], columns) == [
        "식품코드",
        "에너지(kcal)",
        "newField",
    ]
