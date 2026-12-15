from app.eaten_weight import eaten_grams, is_liquid_dish


def test_liquid_dish_names():
    assert is_liquid_dish("찬밥이용닭죽", "staple")
    assert is_liquid_dish("돼지국밥", "one_dish")
    assert is_liquid_dish("시금치나물", "soup")  # 국 역할이면 국물 요리
    assert not is_liquid_dish("탕수육", "main")
    assert not is_liquid_dish("감자 그라탕", "main")
    assert not is_liquid_dish("비빔국수", "one_dish")


def test_porridge_keeps_one_bowl_of_water():
    ings = [("물", 700), ("닭고기_넓적다리_생것", 80), ("쌀밥", 60), ("감자_수미_생것", 70)]
    assert eaten_grams("찬밥이용닭죽", "staple", 909, ings) == 650


def test_soup_keeps_one_bowl_but_not_less_than_solids():
    assert eaten_grams("양배춧국", "soup", 702, [("물", 600), ("양배추_생것", 100)]) == 400
    solids = [("물", 300), ("토마토_생것", 500)]
    assert eaten_grams("토마토국", "soup", 800, solids) == 500


def test_braise_water_boils_off():
    ings = [("물", 300), ("돼지고기_갈비_생것", 80), ("가지_생것", 120)]
    assert eaten_grams("묵은지가지말이", "main", 500, ings) == 200


def test_no_water_keeps_recipe_weight():
    assert eaten_grams("제육볶음", "main", 250, [("돼지고기", 200)]) == 250
    assert eaten_grams("제육볶음", "main", None, [("돼지고기", 200)]) == 200
