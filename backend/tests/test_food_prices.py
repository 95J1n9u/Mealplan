"""재료 값 어림 (app/food_prices.py)."""

import csv

from app.food_prices import CSV_PATH, buying_cost, cost_of, food_prices
from scripts.build_food_prices import MAP_PATH, at_prices, build, eka_prices, kca_prices
from scripts.fetch_meat_prices import parse_months


def test_price_table_matches_the_map():
    """표에 있는 재료는 모두 사람이 적은 짝(price_map.csv)에서 나온 거예요."""
    with MAP_PATH.open(encoding="utf-8", newline="") as f:
        mapped = {r["label"] for r in csv.DictReader(f)}
    assert mapped == set(food_prices())
    # 100g에 50원~20,000원 밖이면 무게를 잘못 적은 거예요
    with CSV_PATH.open(encoding="utf-8", newline="") as f:
        for r in csv.DictReader(f):
            assert 50 <= float(r["won_100g"]) <= 20000, r


def test_cost_of_uses_what_is_eaten(monkeypatch):
    table = {"두부": 500.0, "간장": 900.0}
    monkeypatch.setattr("app.food_prices.food_prices", lambda: table)
    c = cost_of([("두부", 300), ("간장", 10), ("물", 500)])
    assert c.won == 1600 and c.missing == ()
    # 조금 쓰는 재료는 알리지 않고, 많이 쓰면 이름을 알려요
    assert cost_of([("두부", 300), ("산초", 2)]).missing == ()
    assert cost_of([("두부", 300), ("부추", 50), ("쑥갓", 12)]).missing == ("부추", "쑥갓")
    # 값을 모르는 재료가 많으면 금액을 보여 주지 않아요
    assert cost_of([("두부", 100), ("아귀", 200)]) is None
    assert cost_of([("아귀", 200)]) is None and cost_of([]) is None


def test_buying_cost_counts_whole_packs(monkeypatch):
    monkeypatch.setattr("app.food_prices.food_prices", lambda: {"두부": 500.0, "양파": 200.0})
    c = buying_cost([("두부", 300), ("양파", 1500), ("부추", 100)])
    assert c.won == 4500 and c.missing == ("부추",)
    assert buying_cost([("두부", 300), ("부추", 100)]) is None


def test_build_uses_the_middle_price():
    kca = kca_prices([{"상품명": "두부", "판매가격": p} for p in ("1000", "1500", "9000", "")])
    at = at_prices(
        [
            {"품목명": "파", "품종명": "대파", "등급명": "상품", "평균가격": p}
            for p in ("3000", "4000", "3500")
        ]
    )
    rows = build(
        [
            {"label": "두부", "source": "kca", "product": "두부", "grams": "300"},
            {"label": "대파", "source": "at", "product": "파/대파/상품", "grams": "1000"},
        ],
        {"kca": kca, "at": at},
    )
    assert {r["label"]: r["won_100g"] for r in rows} == {"두부": 500, "대파": 350}


def test_meat_prices_come_from_the_average_column():
    page = (
        "<table><tr><td>26년 12월</td><td>2,734</td><td>2,848</td></tr>"
        "<tr><td>26년 11월</td><td>2,795</td></tr></table>"
    )
    months = parse_months(page)
    assert months == {"2026-12": 2734, "2026-11": 2795}
    rows = [{"name": "돼지/삼겹살", "won": str(w)} for w in months.values()]
    assert eka_prices(rows) == {"돼지/삼겹살": 2764.5}
    assert parse_months("<p>점검 중</p>") == {}
