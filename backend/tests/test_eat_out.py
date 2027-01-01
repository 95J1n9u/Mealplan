"""밖에서 먹는 메뉴와 식약처 표의 1인분 (app/eat_out.py)."""

import re
from types import SimpleNamespace

from app.allergens import ALLERGENS, guess_allergens
from app.eat_out import eat_out_menus, find_eat_out, serving_grams


def row(**kw):
    base = dict(
        kind="dish", name_ko="x", food_group=None, category=None, kcal=100, serving_g=None,
        package_g=None,
    )  # fmt: skip
    return SimpleNamespace(**(base | kw))


def test_eat_out_list_is_valid():
    menus = eat_out_menus()
    assert len(menus) >= 80
    keys = [k for m in menus for k in m.keys]
    assert len(keys) == len(set(keys))
    for m in menus:
        assert re.fullmatch(r"D[134]\d\d-\d{9}-\d{4}|D705-\d{9}-\d{4}", m.log_code), m.name
        assert 150 <= m.grams <= 1000, m.name
        assert m.allergens <= ALLERGENS.keys(), m.name
        # 이름과 주재료에서 바로 알 수 있는 알레르기는 빠지면 안 돼요
        assert set(guess_allergens(" ".join((m.name, *m.foods)))) <= m.allergens, m.name


def test_find_eat_out_by_alias():
    assert find_eat_out(["후라이드치킨"], 3)[0].name == "치킨"
    assert find_eat_out(["쌀밥"], 3)[0].name == "공기밥"
    assert find_eat_out(["밥"], 9) == find_eat_out(["공기밥"], 1)
    assert [m.name for m in find_eat_out(["비빔밥"], 9)][:2] == ["비빔밥", "돌솥비빔밥"]


def test_serving_is_one_meal():
    # 급식 조사의 작은 접시 → 식당 1인분
    assert serving_grams(row(food_group="찌개 및 전골류", package_g=200)) == 400
    assert serving_grams(row(food_group="찌개 및 전골류", package_g=450)) == 450
    # 밀키트는 2인분
    kit = row(name_ko="탕수육_간편조리세트_김치피자탕수육", food_group="튀김류", package_g=790)
    assert serving_grams(kit) == 395
    # 업소용 큰 봉지·타 먹는 가루는 한 번 먹는 양
    bulk = row(kind="processed", food_group="면류", category="기타면", kcal=245, package_g=2000)
    assert serving_grams(bulk) == 200
    coffee = row(
        kind="processed", food_group="음료류", category="인스턴트커피", kcal=479, package_g=390
    )
    assert serving_grams(coffee) == 12
    # 혼자 먹는 도시락은 통째로, 1회 섭취참고량보다 작은 포장은 포장만큼
    lunchbox = row(kind="processed", food_group="즉석식품류", kcal=160, package_g=500)
    assert serving_grams(lunchbox) == 500
    assert serving_grams(row(kind="processed", serving_g=210, package_g=110)) == 110
