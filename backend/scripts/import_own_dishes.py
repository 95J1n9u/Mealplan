"""직접 작성한 메뉴를 draft로 넣어요: data/own_dishes.csv + data/own_dish_ingredients.csv

    uv run python -m scripts.import_own_dishes            # 미리보기
    uv run python -m scripts.import_own_dishes --apply    # 저장

넣은 뒤에는 export_review → 사람 검수 → apply_review로 reviewed가 돼요.
"""

import argparse
import sys

from app.ingest.loaders import _read_csv, import_own_dishes
from scripts._common import DATA_DIR, run_db


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="DB에 저장")
    args = parser.parse_args()
    dishes = _read_csv(DATA_DIR / "own_dishes.csv")
    ingredients = _read_csv(DATA_DIR / "own_dish_ingredients.csv")
    report = run_db(lambda s: import_own_dishes(s, dishes, ingredients), commit=args.apply)
    print(
        f"{'저장함' if args.apply else '미리보기(저장 안 함)'}: 새 메뉴 {report.created}, "
        f"고친 메뉴 {report.updated}, 검수 끝나 건너뜀 {report.skipped_not_draft}"
    )
    for u in report.unknown:
        print(f"  foods에 없거나 g이 없는 재료: {u}")
    if report.unknown:
        sys.exit(1)


if __name__ == "__main__":
    main()
