"""고기 부위별 소비자가격 받기: 축산유통정보 다봄(축산물품질평가원) → CSV

공공데이터포털 15164196 "축종별 부위별 가격 통계정보"가 알려 주는 화면이에요
(이용허락범위 제한 없음). 최근 여섯 달의 전국 평균을 달마다 한 줄로 적어요.
build_food_prices.py의 --eka에 넣어요.

    uv run python -m scripts.fetch_meat_prices --end 2026-12 --out ../data/raw/meat_prices.csv
"""

import argparse
import csv
import html
import re
import time
from pathlib import Path

import httpx

URL = "https://www.ekapepia.com/v3/price/consumer/periodPrice.do"
# (축종 코드, 부위 코드, 등급 코드, 우리 이름, 그 값의 무게 g)
ITEMS = [
    ("4304", "27", "", "돼지/삼겹살", 100),
    ("4304", "68", "", "돼지/목심", 100),
    ("4304", "28", "", "돼지/갈비", 100),
    ("4304", "25", "", "돼지/앞다리", 100),
    ("4301", "21", "03", "한우 1등급/안심", 100),
    ("4301", "22", "03", "한우 1등급/등심", 100),
    ("4301", "40", "03", "한우 1등급/양지", 100),
    ("4301", "50", "03", "한우 1등급/갈비", 100),
    ("4301", "36", "03", "한우 1등급/설도", 100),
    ("9901", "99", "", "닭/육계", 1000),
]


def parse_months(page: str) -> dict[str, int]:
    """첫 표에서 "26년 12월 2,734 ..." 줄의 평균 값만 꺼내요."""
    table = re.search(r"<table.*?</table>", page, re.S)
    if table is None:
        return {}
    text = re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", table.group(0))))
    return {
        f"20{y}-{m}": int(won.replace(",", ""))
        for y, m, won in re.findall(r"(\d\d)년 (\d\d)월 ([\d,]+)", text)
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--end", required=True, help="마지막 달 (예: 2026-12)")
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()
    year, month = map(int, args.end.split("-"))
    first = year * 12 + month - 1 - 5
    start = f"{first // 12}-{first % 12 + 1:02d}"
    rows = []
    with httpx.Client(timeout=40, headers={"User-Agent": "Mozilla/5.0"}) as client:
        for kind, spec, grade, name, grams in ITEMS:
            r = client.get(
                URL,
                params={
                    "menuSn": "40", "aggregationUnit": "MONTH", "startDate": start,
                    "endDate": args.end, "livestockType": kind, "spec": spec, "grade": grade,
                    "searchYn": "Y",
                },
            )  # fmt: skip
            r.raise_for_status()
            months = parse_months(r.text)
            print(name, months)
            rows += [
                {"name": name, "month": m, "won": w, "grams": grams} for m, w in months.items()
            ]
            time.sleep(1)
    with args.out.open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, ["name", "month", "won", "grams"], lineterminator="\n")
        w.writeheader()
        w.writerows(rows)


if __name__ == "__main__":
    main()
