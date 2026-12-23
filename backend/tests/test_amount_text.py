from app.amount_text import AmountInfo, amount_text, count_label_fits


def test_rice_in_bowls():
    rice = AmountInfo(plain_rice=True)
    assert amount_text(1.0, 210, rice) == "즉석밥 1개"
    assert amount_text(2.0, 420, rice) == "즉석밥 2개"
    assert amount_text(300 / 210, 300, rice) == "즉석밥 큰 공기 1개"
    assert amount_text(130 / 210, 130, rice) == "즉석밥 작은 공기 1개"


def test_whole_fish_in_maris():
    squid = AmountInfo(piece=("오징어", 100.0, 200.0))
    assert amount_text(1.0, 150, squid) == "오징어 반 마리"
    assert amount_text(2.0, 300, squid) == "오징어 1마리"
    assert amount_text(3.0, 450, squid) == "오징어 1마리 반"


def test_count_items():
    egg = AmountInfo(count=("달걀", 100.0, 50.0))
    assert amount_text(1.0, 100, egg) == "달걀 2개"
    banana = AmountInfo(count=("바나나", 120.0, 120.0))
    assert amount_text(0.5, 60, banana) == "바나나 반 개"
    # 작은 재료는 개수로 안 세요
    shrimp = AmountInfo(count=("새우", 140.0, 15.0))
    assert amount_text(1.0, 140, shrimp) == "1인분"


def test_servings():
    assert amount_text(1.0, 250, AmountInfo()) == "1인분"
    assert amount_text(1.5, 375, None) == "1인분 반"
    assert amount_text(1.3, 300, None) == "약 1인분 반"
    assert amount_text(0.5, 100, None) == "반 인분"


def test_count_label_needs_cut_in_dish_name():
    """닭안심 메뉴가 닭가슴살 재료를 써도 "닭고기 (가슴) 1개"로 적지 않아요."""
    assert count_label_fits("닭가슴살 구이", "닭고기 (가슴)")
    assert not count_label_fits("닭안심 구이", "닭고기 (가슴)")
    assert count_label_fits("삶은 달걀", "달걀")
