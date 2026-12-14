"""식약처 원재료성 식품 표준데이터 CSV를 foods에 넣어요 (mfds_code 기준 upsert).

uv run python -m scripts.import_foods ../data/foods_raw.csv --show-columns   # 열 이름 확인
uv run python -m scripts.import_foods ../data/foods_raw.csv                  # 넣기
"""

import argparse
import sys
from pathlib import Path

from app.ingest.foods_csv import COLUMN_CANDIDATES, iter_food_rows, read_headers, resolve_columns
from app.ingest.loaders import upsert_foods
from scripts._common import run_db


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    parser.add_argument("--show-columns", action="store_true", help="열 이름만 확인하고 끝내요")
    parser.add_argument("--source-version", default=None, help="기본값: CSV 파일 이름")
    args = parser.parse_args()

    headers = read_headers(args.csv)
    found, missing = resolve_columns(headers)
    if args.show_columns or missing:
        print(f"열 {len(headers)}개: {headers}")
        for key in COLUMN_CANDIDATES:
            print(f"  {key:10} → {found.get(key, '(없음)')}")
        if missing:
            sys.exit(
                f"필수 열을 못 찾았어요: {missing}. app/ingest/foods_csv.py 후보에 추가하세요."
            )
        return

    version = args.source_version or args.csv.stem
    rows = list(iter_food_rows(args.csv))
    count = run_db(lambda s: upsert_foods(s, rows, version))
    allergen_count = sum(1 for r in rows if r.allergens)
    print(f"foods {count}개를 넣었어요. 알레르기 코드가 자동으로 붙은 재료: {allergen_count}개")


if __name__ == "__main__":
    main()
