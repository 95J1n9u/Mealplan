"""고친 검수 시트를 반영해요. 기본은 미리보기(DB에 저장 안 함)이고, --apply를 붙여야 저장해요.

    uv run python -m scripts.apply_review ../data/review/dishes_X.csv \
        --ingredients ../data/review/dish_ingredients_X.csv [--apply]

status를 reviewed로 바꾼 메뉴는 검수 기준을 모두 넘을 때만 reviewed가 되고,
못 넘으면 draft로 남기고 이유를 보여줘요.
"""

import argparse
import sys
from pathlib import Path

from app.ingest.loaders import apply_review, m1_status
from scripts._common import run_db


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dishes_csv", type=Path)
    parser.add_argument("--ingredients", type=Path, default=None)
    parser.add_argument("--apply", action="store_true", help="DB에 저장")
    args = parser.parse_args()

    async def work(session):
        report = await apply_review(session, args.dishes_csv, args.ingredients)
        return report, await m1_status(session)

    report, status = run_db(work, commit=args.apply)
    print(f"{'저장함' if args.apply else '미리보기(저장 안 함)'}: 메뉴 {report.updated}개 반영")
    print(f"  이번에 reviewed: {report.reviewed}")
    for dish_id, name, problems in report.kept_draft:
        print(f"  draft 유지 {dish_id} {name}: {'; '.join(problems)}")
    for err in report.errors:
        print(f"  오류: {err}")
    print(f"M1 현황: {status}")
    if report.errors:
        sys.exit(1)


if __name__ == "__main__":
    main()
