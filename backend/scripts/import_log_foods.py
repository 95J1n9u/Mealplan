r"""식약처 가공식품·음식 표준데이터 CSV를 log_foods(기록용 음식)에 넣어요 (식품코드 기준 덮어쓰기).

    uv run python -m scripts.import_log_foods ../data/raw/foods_processed_<날짜>.csv \
        --kind processed
    uv run python -m scripts.import_log_foods ../data/raw/foods_dish_<날짜>.csv --kind dish

식단 엔진은 이 표를 쓰지 않아요. 먹은 걸 기록할 때 완성 음식·제품을 찾는 데만 써요.
"""

import argparse
from dataclasses import asdict
from pathlib import Path

from sqlalchemy.dialects.postgresql import insert

from app.ingest.log_foods import fill_dish_servings, iter_log_food_rows
from app.models import LogFood
from app.models.food import LOG_FOOD_KINDS
from scripts._common import run_db

BATCH = 2000


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    parser.add_argument("--kind", choices=LOG_FOOD_KINDS, required=True)
    args = parser.parse_args()
    version = args.csv.stem
    parsed = list(iter_log_food_rows(args.csv, args.kind))
    if args.kind == "dish":
        print(f"1인분 무게를 비슷한 음식 중앙값으로 채운 음식: {fill_dish_servings(parsed)}개")
    rows = [asdict(r) | {"source_version": version} for r in parsed]

    if not rows:
        raise SystemExit(
            "넣을 행이 없어요. CSV 첫 줄이 한글 열 이름(식품코드, 식품명 등)인지 보세요."
        )

    async def work(session) -> int:
        for i in range(0, len(rows), BATCH):
            stmt = insert(LogFood).values(rows[i : i + BATCH])
            cols = {c: stmt.excluded[c] for c in rows[0] if c != "code"}
            await session.execute(stmt.on_conflict_do_update(index_elements=["code"], set_=cols))
        return len(rows)

    count = run_db(work)
    print(f"log_foods에 {count}개를 넣었어요 ({args.kind}).")


if __name__ == "__main__":
    main()
