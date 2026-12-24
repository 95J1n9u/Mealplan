"""씨앗 파일의 조리 순서 검사: 모든 메뉴에 순서가 있고, 순서 속 알레르기 재료가 재료 표에도 있어요.

알레르기는 재료 표로만 거르니까, 순서 글에만 있는 재료는 알레르기가 있는 사람에게 그대로 나가요.
"""

import gzip
import json
import re
from collections import defaultdict

import pytest

from scripts.catalog_seed import SEED_PATH

# 순서 글의 말 → 그 메뉴 재료에 꼭 붙어 있어야 하는 알레르기 코드
STEP_ALLERGENS = {
    r"달걀|계란|메추리알": "egg",
    r"(?<!딸기)우유|치즈|생크림|요거트|(?<!땅콩)버터(?!넛)": "milk",
    r"땅콩(?!호박)": "peanut",
    r"호두|캐슈넛|(?<!다이)아몬드|피스타치오": "tree_nut",
    r"밀가루|부침가루|빵가루|식빵": "wheat",
    r"두부|간장|된장|두유": "soybean",
    r"새우(?!젓)|새우젓": "shrimp",
    r"오징어|낙지|쭈꾸미|주꾸미|문어": "squid",
    r"전복|홍합|바지락": "shellfish",
    r"돼지고기|삼겹살": "pork",
    r"소고기|쇠고기": "beef",
    r"닭고기|닭가슴살": "chicken",
}
# 순서에는 말만 나오고 넣지는 않는 메뉴
EXCEPTIONS: set[tuple[str, str]] = set()


@pytest.fixture(scope="module")
def seed():
    rows = defaultdict(list)
    with gzip.open(SEED_PATH, "rt", encoding="utf-8") as f:
        for line in f:
            r = json.loads(line)
            rows[r["t"]].append(r["r"])
    return rows


def test_every_dish_has_steps(seed):
    have = {s["dish_id"] for s in seed["recipe_steps"]}
    missing = [
        d["name_ko"] for d in seed["dishes"] if d["status"] == "reviewed" and d["id"] not in have
    ]
    assert missing == []


def test_allergens_in_steps_are_in_ingredients(seed):
    food_codes = defaultdict(set)
    for a in seed["food_allergens"]:
        food_codes[a["food_id"]].add(a["allergen_code"])
    codes = defaultdict(set)
    for i in seed["dish_ingredients"]:
        codes[i["dish_id"]] |= food_codes[i["food_id"]]
    text = defaultdict(str)
    for s in seed["recipe_steps"]:
        text[s["dish_id"]] += " " + " ".join(s["text"].split())
    wrong = [
        (d["name_ko"], m.group(0), code)
        for d in seed["dishes"]
        if d["status"] == "reviewed"
        for word, code in STEP_ALLERGENS.items()
        if code not in codes[d["id"]]
        and (d["name_ko"], code) not in EXCEPTIONS
        and (m := re.search(word, text[d["id"]]))
    ]
    assert not wrong, wrong
