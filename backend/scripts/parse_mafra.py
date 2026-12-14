"""농식품부 레시피 원본(data/raw/mafra_recipes_*.json)을 draft 메뉴로 바꿔요.

    uv run python -m scripts.parse_mafra

결과: data/review/unmatched_mafra.csv (못 맞춘 재료 줄), data/review/fuzzy_matches_mafra.csv
"""

import argparse
import json
import sys
from pathlib import Path

from app.ingest.loaders import parse_mafra_recipes
from app.ingest.recipe_parser import load_alias_exclusions, load_aliases, load_pinch_grams
from scripts._common import DATA_DIR, RAW_DIR, REVIEW_DIR, run_db
from scripts.parse_recipes import write_csv


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--raw", type=Path, default=None)
    args = parser.parse_args()
    raw = args.raw or max(RAW_DIR.glob("mafra_recipes_*.json"), default=None)
    if raw is None:
        sys.exit("원본 파일이 없어요. 먼저 scripts.fetch_mafra를 실행하세요.")
    data = json.loads(raw.read_text(encoding="utf-8"))
    aliases = load_aliases(DATA_DIR / "food_aliases.csv")
    no_nutrition = load_alias_exclusions(DATA_DIR / "food_aliases.csv")
    pinch = load_pinch_grams(DATA_DIR / "pinch_grams.csv")
    report = run_db(lambda s: parse_mafra_recipes(s, data, aliases, pinch, no_nutrition))
    write_csv(
        REVIEW_DIR / "unmatched_mafra.csv",
        report.unmatched,
        ["rcp_seq", "dish_name", "raw", "name", "matched_food", "reason"],
    )
    write_csv(
        REVIEW_DIR / "fuzzy_matches_mafra.csv", report.fuzzy, ["rcp_seq", "name", "matched_food"]
    )
    print(
        f"{raw.name}: 메뉴 {report.dishes}개(draft), 재료 {report.ingredients}줄 연결, "
        f"못 맞춘 줄 {len(report.unmatched)}, 유사도로 맞춘 줄 {len(report.fuzzy)}, "
        f"검수 끝나 건너뛴 메뉴 {report.skipped_not_draft}"
    )


if __name__ == "__main__":
    main()
