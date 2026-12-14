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


def test_unicode_fractions():
    assert rp.parse_line("물 1½컵").qty == 1.5
    assert rp.parse_line("날콩가루 1⅓작은술").qty == 1 + 1 / 3
    assert rp.parse_line("간장 ⅔큰술").qty == 2 / 3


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


def test_matcher_order_exact_alias_token_similar():
    foods = {
        1: "두부",
        2: "마늘_구근_생것",
        3: "마늘_ 가루",
        4: "닭고기_가슴(껍질 제거)_생것",
        5: "호박_애호박_생것",
        6: "파_대파_생것",
        7: "돼지고기_앞다리(주걱살)_생것",
        8: "돼지고기_삼겹살_생것",
        9: "새우류_꽃새우_육_생것_대표_평균",
        10: "새우류_꽃새우_육_삶아서 말린것_대표_평균",
    }
    m = rp.FoodMatcher(foods=foods, aliases={"닭가슴살": "닭고기_가슴(껍질 제거)_생것"})
    assert m.match("두부").method == "exact"
    assert (m.match("닭가슴살").food_id, m.match("닭가슴살").method) == (4, "alias")
    assert (m.match("마늘").food_id, m.match("마늘").method) == (2, "token")  # 가루보다 생것
    assert m.match("애호박").food_id == 5  # 두 번째 단계로도 찾음
    assert m.match("대파").food_id == 6
    assert m.match("돼지고기 앞다리살").food_id == 7  # 부위 단어가 든 재료 우선
    assert m.match("꽃새우").food_id == 9  # 말린 것보다 생것
    similar = m.match("애호박즙")
    assert similar is not None and similar.method == "similar" and similar.food_id == 5
    assert m.match("트러플") is None
    prefixed = m.match("조선대파")  # 꾸밈말을 떼고 찾은 건 사람 확인 대상
    assert prefixed is not None and prefixed.food_id == 6 and prefixed.method == "similar"


def test_name_tokens():
    assert rp.name_tokens("닭고기_가슴(껍질 제거)_생것") == ["닭고기", "가슴", "생것"]
    assert rp.base_name("두부, 부침용") == "두부"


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


@pytest.mark.parametrize(
    ("name", "cuisine"),
    [
        ("감자미역국", "korean"),
        ("치커리샐러드와 올리브 마늘 소스", "western"),
        ("사과소스폭찹", "western"),
        ("두부 마파 덮밥", "chinese"),
        ("연어 초밥", "japanese"),
        ("새우 팟타이", "other"),
        ("닭가슴살 그린커리 샐러드", "other"),
        ("치커리 무침", "korean"),
    ],
)
def test_guess_cuisine(name, cuisine):
    assert rp.guess_cuisine(name) == cuisine


@pytest.mark.parametrize(
    ("text", "parts"),
    [
        ("상추 7g [소스소개] 저나트륨된장소스:된장 1.6g", ["상추 7g", "된장 1.6g"]),
        ("후추 0.25g - 소스 : 수박 15g", ["후추 0.25g", "수박 15g"]),
        ("물 20g [소스소개] 초간장:간장 2g", ["물 20g", "간장 2g"]),
        ("올리브유 4 소스: 오미자 액기스 1g", ["올리브유 4", "오미자 액기스 1g"]),
        ("재료 양배추(40g), 양념 소금(0.5g)", ["양배추(40g)", "양념 소금(0.5g)"]),
        ("쌀 1-2컵, 물 1 - 2컵", ["쌀 1-2컵", "물 1 - 2컵"]),
    ],
)
def test_split_parts_mid_line_sections(text, parts):
    assert rp.split_parts(text) == parts


def test_to_grams_pinch_only_for_listed_seasonings():
    salt = rp.parse_line("소금 약간")
    assert rp.to_grams(salt, {}) == (None, "수량 없음")
    assert rp.to_grams(salt, {}, 0.5) == (0.5, rp.PINCH_NOTE)
    # 수량이 있으면 기본 g을 쓰지 않아요
    assert rp.to_grams(rp.parse_line("소금 2g"), {}, 0.5)[0] == 2


@pytest.mark.parametrize(
    ("raw", "qty", "unit", "grams"),
    [
        ("달걀(1개)", 1.0, "개", None),
        ("새우(대하, 3마리)", 3.0, "마리", None),
        ("양파 1/2개(100g)", 0.5, "개", 100.0),
        ("두부(100g, 1/3모)", None, None, 100.0),
    ],
)
def test_parse_line_count_in_parentheses(raw, qty, unit, grams):
    line = rp.parse_line(raw)
    assert (line.qty, line.unit, line.grams) == (qty, unit, grams)


@pytest.mark.parametrize(
    ("text", "n"),
    [("[ 2인분 ] 삼겹살(200g)", 2), ("[1인분]조선부추 50g", 1), ("두부 100g", 1), ("100인분", 1)],
)
def test_servings_in_parts(text, n):
    assert rp.servings_in_parts(text) == n


def test_bare_numbers_read_as_grams_only_when_most_lines_lack_units():
    bare = [rp.parse_line(t) for t in ("양파 15", "간장 4", "밥 180", "소금 약간")]
    assert rp.bare_numbers_are_grams(bare)
    mixed = [rp.parse_line(t) for t in ("달걀 2", "양파 1/2개", "간장 1큰술", "물 200g")]
    assert not rp.bare_numbers_are_grams(mixed)


@pytest.mark.parametrize(
    ("raw", "qty", "unit"), [("부추 1/2단", 0.5, "단"), ("팽이버섯 1팩", 1, "팩")]
)
def test_parse_line_bundle_units(raw, qty, unit):
    line = rp.parse_line(raw)
    assert (line.qty, line.unit, rp.unit_key(line.unit)) == (qty, unit, "개")


def test_matcher_uses_last_word_after_group_label():
    foods = {1: "파_생것", 2: "생강_뿌리줄기_생것"}
    aliases = {"다진파": "파_생것", "생강즙": "생강_뿌리줄기_생것"}
    m = rp.FoodMatcher(foods=foods, aliases=aliases)
    assert m.match("[양념장] 다진파").food_id == 1
    assert m.match("고기완자양념 생강즙").food_id == 2


def test_matcher_marks_no_nutrition_aliases(tmp_path):
    path = tmp_path / "aliases.csv"
    path.write_text(
        "alias,name_ko,nutrition\n국멸치,멸치_말린것,제외\n멸치,멸치_말린것,\n", encoding="utf-8"
    )
    m = rp.FoodMatcher(
        foods={1: "멸치_말린것"},
        aliases=rp.load_aliases(path),
        no_nutrition=rp.load_alias_exclusions(path),
    )
    assert m.match("국멸치").in_nutrition is False
    assert m.match("멸치").in_nutrition is True
    assert m.match("멸치_말린것").in_nutrition is True
