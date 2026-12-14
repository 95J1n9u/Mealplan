"""자체 보정 자료를 넣어요.

data/own_foods.csv, food_units.csv, purchase_units.csv, food_allergens.csv

uv run python -m scripts.import_reference
"""

import sys

from app.ingest.loaders import import_reference
from scripts._common import DATA_DIR, run_db


def main() -> None:
    report = run_db(lambda s: import_reference(s, DATA_DIR))
    print(
        f"자체 재료 {report.own_foods}, 단위 {report.food_units}, "
        f"구매 단위 {report.purchase_units}, 알레르기 {report.food_allergens}"
    )
    for name in report.unknown_names:
        print(f"  foods에 없는 이름: {name}")
    for err in report.errors:
        print(f"  오류: {err}")
    if report.errors:
        sys.exit(1)


if __name__ == "__main__":
    main()
