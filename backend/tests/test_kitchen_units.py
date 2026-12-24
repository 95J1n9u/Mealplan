"""재료 양의 부엌 단위 (큰술·개·쪽·장)."""

from app.kitchen_units import kitchen_unit


def test_seasonings_are_measured_by_spoon():
    assert kitchen_unit("간장") == ("큰술", 17.0)
    assert kitchen_unit("고춧가루_분말화한것") == ("큰술", 7.0)
    # 다진 마늘은 큰술, 통마늘은 쪽
    assert kitchen_unit("마늘_구근_다진것") == ("큰술", 15.0)
    assert kitchen_unit("마늘_구근_생것", 5.0) == ("쪽", 5.0)


def test_whole_foods_are_counted_when_one_weight_is_known():
    assert kitchen_unit("양파_생것", 200.0) == ("개", 200.0)
    assert kitchen_unit("식빵", 35.0) == ("장", 35.0)
    assert kitchen_unit("달걀_삶은것") == ("개", 50.0)
    assert kitchen_unit("양파_생것") is None  # 한 개 무게를 모르면 그램만


def test_meat_and_dried_foods_stay_in_grams():
    assert kitchen_unit("닭고기_가슴(껍질 제거)_생것", 120.0) is None
    assert kitchen_unit("표고버섯_재배_말린것", 15.0) is None
    assert kitchen_unit("고추_빨간색_말린것", 10.0) is None
