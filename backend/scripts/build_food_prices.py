"""재료 값 표 만들기: 공공데이터 세 개 + data/price_map.csv → app/food_prices.csv

받는 곳 (모두 이용허락범위 제한 없음):
- kca: 한국소비자원_생필품 가격 정보 (15083256). 매달 한 번 새로 나와요
- at:  한국농수산식품유통공사_월별 농축수산물 소매가격 정보 (15087482). 일 년에 한 번
- eka: 축산물품질평가원 축산유통정보의 고기 부위별 소비자가격 (fetch_meat_prices.py로 받아요)

값은 가운데 값(중앙값)이에요. kca는 매장마다, at과 eka는 달마다 다른 값의 가운데예요.
무게(grams)는 사람이 price_map.csv에 적어요: 그 상품 하나에서 먹을 수 있는 무게.

    uv run python -m scripts.build_food_prices --kca 생필품.csv --at 소매가격.csv --eka 고기.csv
"""

import argparse
import csv
from collections import defaultdict
from pathlib import Path
from statistics import median

from app.food_prices import CSV_PATH

MAP_PATH = Path(__file__).resolve().parents[2] / "data" / "price_map.csv"


def _rows(path: Path) -> list[dict[str, str]]:
    raw = path.read_bytes()
    try:
        text = raw.decode("utf-8-sig")
    except UnicodeDecodeError:
        text = raw.decode("cp949", errors="replace")
    return list(csv.DictReader(text.splitlines()))


def kca_prices(rows: list[dict[str, str]]) -> dict[str, float]:
    found: dict[str, list[float]] = defaultdict(list)
    for r in rows:
        try:
            found[r["상품명"]].append(float(r["판매가격"]))
        except (ValueError, TypeError):
            continue
    return {k: median(v) for k, v in found.items()}


def at_prices(rows: list[dict[str, str]]) -> dict[str, float]:
    found: dict[str, list[float]] = defaultdict(list)
    for r in rows:
        found["/".join((r["품목명"], r["품종명"], r["등급명"]))].append(float(r["평균가격"]))
    return {k: median(v) for k, v in found.items()}


def eka_prices(rows: list[dict[str, str]]) -> dict[str, float]:
    found: dict[str, list[float]] = defaultdict(list)
    for r in rows:
        found[r["name"]].append(float(r["won"]))
    return {k: median(v) for k, v in found.items()}


def build(mapping: list[dict[str, str]], prices: dict[str, dict[str, float]]) -> list[dict]:
    """장보기 이름마다 100g 값. 상품이 여럿이면 그 가운데 값이에요."""
    found: dict[str, list[tuple[float, str, str]]] = defaultdict(list)
    for m in mapping:
        price = prices[m["source"]].get(m["product"])
        if price is None:
            raise SystemExit(f"가격 자료에 없는 상품이에요: {m['label']} ← {m['product']}")
        found[m["label"]].append((price / float(m["grams"]) * 100, m["source"], m["product"]))
    return [
        {
            "label": label,
            "won_100g": round(median(w for w, _, _ in rows)),
            "source": rows[0][1],
            "products": ";".join(p.strip() for _, _, p in rows),
        }
        for label, rows in sorted(found.items())
    ]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--kca", type=Path, required=True)
    ap.add_argument("--at", type=Path, required=True)
    ap.add_argument("--eka", type=Path, required=True)
    args = ap.parse_args()
    with MAP_PATH.open(encoding="utf-8", newline="") as f:
        mapping = list(csv.DictReader(f))
    out = build(
        mapping,
        {
            "kca": kca_prices(_rows(args.kca)),
            "at": at_prices(_rows(args.at)),
            "eka": eka_prices(_rows(args.eka)),
        },
    )
    with CSV_PATH.open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, ["label", "won_100g", "source", "products"], lineterminator="\n")
        w.writeheader()
        w.writerows(out)
    print(f"재료 {len(out)}가지 값을 적었어요 → {CSV_PATH}")


if __name__ == "__main__":
    main()
