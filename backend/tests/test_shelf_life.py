"""재료 보관 기간 어림 (app/shelf_life.py)."""

import pytest

from app.shelf_life import FREEZER_DAYS, shelf_life


@pytest.mark.parametrize(
    ("name", "aisle", "days", "freezable"),
    [
        ("콩나물_생것", "veg", 3, False),
        ("상추_풍성_청상추_생것", "veg", 4, False),
        ("두부", "dairy_egg", 4, False),
        ("어묵", "seafood", 7, True),  # "묵"이 아니에요
        ("양파_생것", "veg", 21, False),  # "파_"가 아니에요
        ("파_대파_생것", "veg", 6, False),
        ("닭고기_가슴(껍질 제거)_생것", "meat", 2, True),
        ("홍합류_진주담치_육_생것_충무_평균", "seafood", 2, True),  # 산지 이름의 "무_"가 아니에요
        ("멸치_전체_말린것_대표_평균", "seafood", 180, False),
        ("쌀밥", "grain", 180, False),
    ],
)
def test_shelf_life(name, aisle, days, freezable):
    life = shelf_life(name, aisle)
    assert (life.fridge_days, life.freezable) == (days, freezable)


def test_freezable_food_keeps_until_freezer_days():
    assert shelf_life("돼지고기_앞다리_생것", "meat").usable_days == FREEZER_DAYS
    assert shelf_life("콩나물_생것", "veg").usable_days == 3
