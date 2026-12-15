"""메뉴·재료 데이터(카탈로그)를 저장소 파일로 내보내고, 빈 DB에 다시 넣어요.

    uv run python -m scripts.catalog_seed dump          # DB → data/seed/catalog.jsonl.gz
    uv run python -m scripts.catalog_seed load          # 파일 → DATABASE_URL의 DB (마이그레이션 뒤)
    uv run python -m scripts.catalog_seed load --force  # 비우고 다시 넣기 (식단 기록도 지워짐)

공개 저장소에 올라가는 파일이라 메뉴·재료 표만 담아요. 사용자·식단·동의·구독 같은 개인 데이터와
비밀값은 절대 넣지 않아요. 클라우드 세션이나 새 DB(Render 무료 DB 만료 등)를 채울 때 써요.
"""

import argparse
import gzip
import json
import sys
from datetime import date, datetime
from typing import Any

from sqlalchemy import Table, func, insert, select, text

from app.models import Base
from scripts._common import DATA_DIR, run_db

SEED_PATH = DATA_DIR / "seed" / "catalog.jsonl.gz"
# 넣는 순서대로 (외래 키). 개인 데이터 표는 여기에 넣지 않아요.
CATALOG_TABLES = (
    "aisles",
    "foods",
    "food_allergens",
    "food_units",
    "purchase_units",
    "dishes",
    "dish_ingredients",
    "recipe_steps",
)
BATCH = 1000


def _table(name: str) -> Table:
    return Base.metadata.tables[name]


def _encode(value: Any) -> Any:
    if isinstance(value, datetime | date):
        return value.isoformat()
    return value


def _decoder(table: Table):
    parsers = {}
    for col in table.columns:
        try:
            py = col.type.python_type
        except NotImplementedError:
            continue
        if py is datetime:
            parsers[col.name] = datetime.fromisoformat
        elif py is date:
            parsers[col.name] = date.fromisoformat

    def decode(row: dict) -> dict:
        for name, parse in parsers.items():
            if row.get(name) is not None:
                row[name] = parse(row[name])
        return row

    return decode


async def _dump(session) -> None:
    SEED_PATH.parent.mkdir(parents=True, exist_ok=True)
    counts = {}
    with gzip.open(SEED_PATH, "wt", encoding="utf-8", compresslevel=9) as f:
        for name in CATALOG_TABLES:
            table = _table(name)
            pk = list(table.primary_key.columns)
            rows = (await session.execute(select(table).order_by(*pk))).mappings().all()
            for row in rows:
                record = {k: _encode(v) for k, v in row.items()}
                f.write(json.dumps({"t": name, "r": record}, ensure_ascii=False) + "\n")
            counts[name] = len(rows)
    size = SEED_PATH.stat().st_size / 1024
    print(f"{SEED_PATH} ({size:.0f}KB):", ", ".join(f"{t} {n}" for t, n in counts.items()))


async def _load(session, force: bool) -> None:
    has = await session.scalar(select(func.count()).select_from(_table("foods")))
    if has and not force:
        sys.exit("이미 재료 데이터가 있어요. 다시 넣으려면 --force (식단 기록도 함께 지워져요).")
    # 마이그레이션이 넣어 둔 기본 행(진열대 등)과 겹치지 않게 비워요.
    await session.execute(text(f"truncate {', '.join(CATALOG_TABLES)} cascade"))
    rows: dict[str, list[dict]] = {name: [] for name in CATALOG_TABLES}
    with gzip.open(SEED_PATH, "rt", encoding="utf-8") as f:
        for line in f:
            item = json.loads(line)
            rows[item["t"]].append(item["r"])
    for name in CATALOG_TABLES:
        table = _table(name)
        decode = _decoder(table)
        batch = [decode(r) for r in rows[name]]
        for i in range(0, len(batch), BATCH):
            await session.execute(insert(table), batch[i : i + BATCH])
        # id 자동 번호를 넣은 값 다음부터 이어 가게 맞춰요.
        if "id" in table.columns and batch:
            await session.execute(
                text(
                    f"select setval(pg_get_serial_sequence('{name}', 'id'), "
                    f"(select max(id) from {name}))"
                )
            )
    print("넣었어요:", ", ".join(f"{t} {len(r)}" for t, r in rows.items()))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["dump", "load"])
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()
    if args.action == "dump":
        run_db(_dump, commit=False)
    else:
        run_db(lambda s: _load(s, args.force))


if __name__ == "__main__":
    main()
