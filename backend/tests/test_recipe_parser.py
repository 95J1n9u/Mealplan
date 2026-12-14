import pytest

from app.ingest import recipe_parser as rp

# (원문, 기대 재료명, 기대 그램) — 그램이 None이면 food_units 환산이 필요한 줄
LINES = [
    ("두부 100g", "두부", 100),
    ("양파 1/2개(100g)", "양파", 100),
    ("연두부 75g(3/4모)", "연두부", 75),
    ("칵테일새우 20g(5마리)", "칵테일새우", 20),
    ("달걀 30g(1/2개)", "달걀", 30),
    ("생크림 13g(1큰술)", "생크림", 13),
    ("설탕 5g(1작은술)", "설탕", 5),
    ("시금치 10g(3줄기)", "시금치", 10),
    ("닭가슴살 100g", "닭가슴살", 100),
    ("돼지고기 앞다리살 150g", "돼지고기 앞다리살", 150),
    ("다진 마늘 5g", "마늘", 5),
    ("오징어 1/2마리(80g)", "오징어", 80),
    ("저염간장 1작은술(5ml)", "저염간장", 5),
    ("물 200ml", "물", 200),
    ("우유 1컵(200mL)", "우유", 200),
    ("쌀 0.5kg", "쌀", 500),
    ("참기름 2g(1/3작은술)", "참기름", 2),
    ("두부(부침용) 100g", "두부", 100),
    ("애호박 1/3개(90g)", "애호박", 90),
    ("소고기 우둔 80 g", "소고기 우둔", 80),
    ("고춧가루 1.5g", "고춧가루", 1.5),
    ("대파 10~20g", "대파", 15),
    ("멸치육수 1/2컵(100ml)", "멸치육수", 100),
    ("현미밥 210g(1공기)", "현미밥", 210),
    ("브로콜리 50그램", "브로콜리", 50),
    ("간장 1큰술", "간장", None),
    ("양파 1/2개", "양파", None),
    ("마늘 2쪽", "마늘", None),
    ("소금 약간", "소금", None),
    ("후추 조금", "후추", None),
]


@pytest.mark.parametrize(("raw", "name", "grams"), LINES)
def test_parse_line(raw, name, grams):
    line = rp.parse_line(raw)
    assert line.name == name
    assert line.grams == grams


def test_split_parts_drops_titles_and_section_labels():
    text = (
        "새우두부계란찜\n연두부 75g(3/4모), 칵테일새우 20g(5마리), 달걀 30g(1/2개)\n"
        "고명\n시금치 10g(3줄기)\n●양념장 : 간장 5g(1작은술), 참기름 2g"
    )
    assert rp.split_parts(text) == [
        "연두부 75g(3/4모)",
        "칵테일새우 20g(5마리)",
        "달걀 30g(1/2개)",
        "시금치 10g(3줄기)",
        "간장 5g(1작은술)",
        "참기름 2g",
    ]


def test_split_parts_keeps_commas_inside_parentheses():
    assert rp.split_parts("[재료] 두부(100g, 1/3모), 소금 약간") == [
        "두부(100g, 1/3모)",
        "소금 약간",
    ]


def test_to_grams_uses_food_units_then_default_volume():
    assert rp.to_grams(rp.parse_line("양파 1/2개"), {"개": 200.0}) == (100.0, None)
    assert rp.to_grams(rp.parse_line("마늘 2쪽"), {"개": 5.0}) == (10.0, None)
    grams, note = rp.to_grams(rp.parse_line("간장 1큰술"), {})
    assert grams == 15.0 and note and "밀도" in note
    assert rp.to_grams(rp.parse_line("양파 1개"), {}) == (None, "단위 환산 없음(개)")
    assert rp.to_grams(rp.parse_line("소금 약간"), {"g": 1})[0] is None


def test_matcher_order_exact_alias_base_similar():
    foods = {
        1: "두부, 부침용",
        2: "두부",
        3: "마늘, 생것",
        4: "닭고기, 가슴살, 생것",
        5: "애호박, 생것",
    }
    m = rp.FoodMatcher(foods=foods, aliases={"닭가슴살": "닭고기, 가슴살, 생것"})
    assert m.match("두부").method == "exact"
    assert m.match("두부").food_id == 2
    assert m.match("닭가슴살").food_id == 4
    assert m.match("닭가슴살").method == "alias"
    assert m.match("마늘").food_id == 3
    assert m.match("마늘").method == "base"
    similar = m.match("애호박전용")
    assert similar is not None and similar.method == "similar" and similar.food_id == 5
    assert m.match("트러플") is None


@pytest.mark.parametrize(
    ("pat", "ratio", "role"),
    [
        ("밥", None, "staple"),
        ("일품", None, "one_dish"),
        ("국&찌개", None, "soup"),
        ("후식", None, "snack"),
        ("반찬", 0.4, "main"),
        ("반찬", 0.1, "side"),
        ("기타", None, None),
    ],
)
def test_slot_role(pat, ratio, role):
    assert rp.slot_role_for(pat, ratio) == role


def test_recipe_steps_clean_and_skip_images():
    row = {"MANUAL01": "1. 두부를 썬다.a", "MANUAL02": "", "MANUAL03": "2. 굽는다.b"}
    row["MANUAL_IMG01"] = "http://example.com/1.jpg"
    assert rp.recipe_steps(row) == ["두부를 썬다.", "굽는다."]


def test_parse_tags():
    assert rp.parse_tags("#두부, 저염,두부") == ["두부", "저염"]
