"""검수 시트를 내보내요: data/review/dishes_날짜.csv, dish_ingredients_날짜.csv

uv run python -m scripts.export_review                  # draft만
uv run python -m scripts.export_review --status draft reviewed
"""

import argparse
from datetime import datetime

from app.ingest.loaders import export_review
from scripts._common import REVIEW_DIR, run_db


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--status", nargs="+", default=["draft"])
    args = parser.parse_args()
    stamp = datetime.now().strftime("%Y%m%d_%H%M")
    dish_path, ing_path, n = run_db(
        lambda s: export_review(s, REVIEW_DIR, args.status, stamp), commit=False
    )
    print(f"메뉴 {n}개를 내보냈어요.\n  {dish_path}\n  {ing_path}")


if __name__ == "__main__":
    main()
