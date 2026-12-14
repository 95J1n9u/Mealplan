"""저장해 둔 레시피 원본을 draft 메뉴로 넣어요. 이미 검수된(reviewed) 메뉴는 건드리지 않아요.

    uv run python -m scripts.parse_recipes                 # data/raw의 가장 최근 cookrcp01_*.json
    uv run python -m scripts.parse_recipes --raw 파일.json

결과: data/review/unmatched.csv (못 맞춘 재료 줄), data/review/fuzzy_matches.csv (유사도로 맞춘 줄)
"""

import argparse
import csv
import sys
from pathlib import Path

from app.ingest.loaders import load_raw_recipes, parse_recipes
from app.ingest.recipe_parser import load_alias_exclusions, load_aliases, load_pinch_grams
from scripts._common import DATA_DIR, RAW_DIR, REVIEW_DIR, run_db


def write_csv(path: Path, rows: list[dict], fields: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(rows)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--raw", type=Path, default=None)
    args = parser.parse_args()

    raw = args.raw or max(RAW_DIR.glob("cookrcp01_*.json"), default=None)
    if raw is None:
        sys.exit("원본 파일이 없어요. 먼저 scripts.fetch_recipes를 실행하세요.")
    rows = load_raw_recipes(raw)
    aliases = load_aliases(DATA_DIR / "food_aliases.csv")
    no_nutrition = load_alias_exclusions(DATA_DIR / "food_aliases.csv")
    pinch = load_pinch_grams(DATA_DIR / "pinch_grams.csv")
    report = run_db(lambda s: parse_recipes(s, rows, aliases, pinch, no_nutrition))

    write_csv(
        REVIEW_DIR / "unmatched.csv",
        report.unmatched,
        ["rcp_seq", "dish_name", "raw", "name", "matched_food", "reason"],
    )
    write_csv(REVIEW_DIR / "fuzzy_matches.csv", report.fuzzy, ["rcp_seq", "name", "matched_food"])
    print(
        f"{raw.name}: 메뉴 {report.dishes}개(draft), 재료 {report.ingredients}줄 연결, "
        f"못 맞춘 줄 {len(report.unmatched)}, 유사도로 맞춘 줄 {len(report.fuzzy)}, "
        f"검수 끝나 건너뛴 메뉴 {report.skipped_not_draft}"
    )


if __name__ == "__main__":
    main()
