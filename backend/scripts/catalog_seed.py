"""메뉴·재료 데이터(카탈로그)를 저장소 파일로 내보내고, 빈 DB에 다시 넣어요.

    uv run python -m scripts.catalog_seed dump          # DB → data/seed/catalog.jsonl.gz
    uv run python -m scripts.catalog_seed load          # 파일 → DATABASE_URL의 DB (마이그레이션 뒤)
    uv run python -m scripts.catalog_seed load --force  # 비우고 다시 넣기 (식단 기록도 지워짐)
    uv run python -m scripts.catalog_seed sync          # 이미 쓰는 DB에 새 메뉴만 더하기 (미리보기)
    uv run python -m scripts.catalog_seed sync --apply  # 저장

sync는 운영 DB(Render)처럼 식단 기록이 있어 비울 수 없는 DB에 씨앗 파일의 메뉴를 맞춰요.
메뉴는 (source, source_ref)로 같은 메뉴인지 봐요.
- DB에 없는 메뉴는 재료·조리 순서와 함께 더해요.
- DB에 draft로만 있는 메뉴는 씨앗 파일 내용으로 바꿔요.
- DB에서 검수가 끝난 메뉴(reviewed·hidden)는 씨앗 파일도 검수가 끝났고 내용(상태·태그·영양·재료
  등)이 다를 때만 바꿔요. 숨김(hidden)이나 태그·재료 고침을 운영 DB에 옮길 때 써요. 씨앗 파일이
  draft면 검수 끝난 DB 메뉴를 되돌리지 않아요.
메뉴 id는 그대로 두어서 식단 기록은 그대로 이어져요. 재료는 id와 이름이 모두 같은 DB 재료로만
이어요. 이름이 다르면 그 메뉴는 건너뛰고 알려 줘요. 재료의 알레르기 표시는 빠진 것만 더하고
지우지 않아요. 여러 번 돌려도 같은 결과예요.

공개 저장소에 올라가는 파일이라 메뉴·재료 표만 담아요. 사용자·식단·동의·구독 같은 개인 데이터와
비밀값은 절대 넣지 않아요. 클라우드 세션이나 새 DB(Render 무료 DB 만료 등)를 채울 때 써요.
"""

import argparse
import gzip
import json
import sys
from datetime import date, datetime
from typing import Any

from sqlalchemy import Table, delete, func, insert, select, text, update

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


def _read_seed() -> dict[str, list[dict]]:
    rows: dict[str, list[dict]] = {name: [] for name in CATALOG_TABLES}
    with gzip.open(SEED_PATH, "rt", encoding="utf-8") as f:
        for line in f:
            item = json.loads(line)
            rows[item["t"]].append(item["r"])
    return rows


# 씨앗 파일과 DB 메뉴가 같은지 볼 때 빼는 열
_IGNORED = ("id", "updated_at")
_ING_KEYS = ("food_id", "grams_per_serving", "optional", "raw_text", "in_nutrition")


def _ing_key(rows) -> list[tuple]:
    return sorted(tuple(r[k] for k in _ING_KEYS) for r in rows)


async def _sync(session, seed: dict[str, list[dict]] | None = None) -> dict[str, list[str]]:
    """씨앗 파일의 메뉴를 DB에 맞춰요 (위 설명). 결과: 더함·바꿈·건너뜀 메뉴 이름."""
    # 배포 때 서버가 켜지기 전에 돌아요. 다른 연결에 막히면 기다리지 말고 끝내요
    await session.execute(text("SET LOCAL lock_timeout = '30s'"))
    seed = seed if seed is not None else _read_seed()
    foods = _table("foods")
    dishes = _table("dishes")
    ings = _table("dish_ingredients")
    steps = _table("recipe_steps")
    db_food_names = dict((await session.execute(select(foods.c.id, foods.c.name_ko))).all())
    seed_food_names = {r["id"]: r["name_ko"] for r in seed["foods"]}
    db_rows = {
        (r["source"], r["source_ref"]): dict(r)
        for r in (await session.execute(select(dishes))).mappings().all()
    }
    db_ings: dict[int, list[dict]] = {}
    for r in (await session.execute(select(ings))).mappings().all():
        db_ings.setdefault(r["dish_id"], []).append(dict(r))
    db_steps: dict[int, list[str]] = {}
    for r in (await session.execute(select(steps).order_by(steps.c.step_no))).mappings().all():
        db_steps.setdefault(r["dish_id"], []).append(r["text"])
    seed_ings: dict[int, list[dict]] = {}
    for r in seed["dish_ingredients"]:
        seed_ings.setdefault(r["dish_id"], []).append(r)
    seed_steps: dict[int, list[dict]] = {}
    for r in seed["recipe_steps"]:
        seed_steps.setdefault(r["dish_id"], []).append(r)
    decode = _decoder(dishes)
    report: dict[str, list[str]] = {"added": [], "updated": [], "skipped": []}

    for row in seed["dishes"]:
        if row.get("source_ref") is None:
            continue
        found = db_rows.get((row["source"], row["source_ref"]))
        its = seed_ings.get(row["id"], [])
        if found is not None:
            if row["status"] == "draft":
                continue  # 씨앗 파일이 draft면 DB를 바꾸지 않아요
            want_steps = [
                s["text"] for s in sorted(seed_steps.get(row["id"], []), key=lambda s: s["step_no"])
            ]
            if (
                found["status"] != "draft"
                and not _differs(decode(_strip(row)), found, its, db_ings.get(found["id"], []))
                and want_steps == db_steps.get(found["id"], [])
            ):
                continue  # 이미 같아요 (만드는 순서까지)
        bad = [
            seed_food_names.get(i["food_id"], str(i["food_id"]))
            for i in its
            if db_food_names.get(i["food_id"]) != seed_food_names.get(i["food_id"])
        ]
        if bad:
            report["skipped"].append(f"{row['name_ko']} (DB에 없는 재료: {', '.join(bad)})")
            continue
        values = decode(_strip(row))
        if found is None:
            dish_id = await session.scalar(insert(dishes).values(**values).returning(dishes.c.id))
            report["added"].append(row["name_ko"])
        else:
            dish_id = found["id"]
            await session.execute(update(dishes).where(dishes.c.id == dish_id).values(**values))
            await session.execute(delete(ings).where(ings.c.dish_id == dish_id))
            await session.execute(delete(steps).where(steps.c.dish_id == dish_id))
            report["updated"].append(row["name_ko"])
        ing_rows = [{**_without(i, "id"), "dish_id": dish_id} for i in its]
        if ing_rows:
            await session.execute(insert(ings), [_decoder(ings)(r) for r in ing_rows])
        step_rows = [{**s, "dish_id": dish_id} for s in seed_steps.get(row["id"], [])]
        if step_rows:
            await session.execute(insert(steps), [_decoder(steps)(r) for r in step_rows])
    report["units"] = await _sync_purchase_units(session, seed, db_food_names, seed_food_names)
    report["allergens"] = await _sync_allergens(session, seed, db_food_names, seed_food_names)
    await session.flush()
    return report


async def _sync_allergens(
    session, seed: dict[str, list[dict]], db_food_names: dict, seed_food_names: dict
) -> list[str]:
    """재료 알레르기: 씨앗 파일에 있고 DB에 없는 표시를 더해요 (빼지는 않아요, 이름으로 맞춤).

    규칙을 고쳐도(배추김치 → 새우·생선) 메뉴만 맞추면 운영 DB에는 옛 표시가 남아서 넣었어요.
    """
    table = _table("food_allergens")
    # 이름이 같은 재료가 여러 줄이면 모두에 더해요 (빠뜨리는 쪽보다 안전해요)
    by_name: dict[str, list[int]] = {}
    for food_id, name in db_food_names.items():
        by_name.setdefault(name, []).append(food_id)
    pairs = select(table.c.food_id, table.c.allergen_code)
    have = {tuple(r) for r in (await session.execute(pairs)).all()}
    rows = {
        (food_id, r["allergen_code"])
        for r in seed.get("food_allergens", [])
        for food_id in by_name.get(seed_food_names.get(r["food_id"]), [])
    } - have
    if rows:
        await session.execute(
            insert(table), [{"food_id": f, "allergen_code": c} for f, c in sorted(rows)]
        )
    return sorted({db_food_names[f] for f, _ in rows})


async def _sync_purchase_units(
    session, seed: dict[str, list[dict]], db_food_names: dict, seed_food_names: dict
) -> list[str]:
    """장보기 판매 단위: 씨앗 파일에 있는 재료는 그 단위로 통째로 바꿔요 (재료는 이름으로 맞춤)."""
    units = _table("purchase_units")
    db_ids = {name: fid for fid, name in db_food_names.items()}
    wanted: dict[int, list[tuple]] = {}
    for r in seed.get("purchase_units", []):
        food_id = db_ids.get(seed_food_names.get(r["food_id"]))
        if food_id is not None:
            wanted.setdefault(food_id, []).append((r["label"], float(r["grams"]), r["sort"]))
    have: dict[int, list[tuple]] = {}
    for r in (await session.execute(select(units))).mappings().all():
        have.setdefault(r["food_id"], []).append((r["label"], float(r["grams"]), r["sort"]))
    changed = []
    for food_id, rows in wanted.items():
        if sorted(rows) == sorted(have.get(food_id, [])):
            continue
        await session.execute(delete(units).where(units.c.food_id == food_id))
        await session.execute(
            insert(units),
            [{"food_id": food_id, "label": lb, "grams": g, "sort": so} for lb, g, so in rows],
        )
        changed.append(db_food_names[food_id])
    return changed


def _strip(row: dict) -> dict:
    return {k: v for k, v in row.items() if k not in _IGNORED}


def _differs(values: dict, db_row: dict, seed_its: list[dict], db_its: list[dict]) -> bool:
    """씨앗 파일 메뉴(values)와 DB 메뉴가 다른지: 메뉴 열이나 재료가 하나라도 다르면 True."""
    if any(db_row.get(k) != v for k, v in values.items()):
        return True
    return _ing_key(seed_its) != _ing_key(db_its)


def _without(row: dict, key: str) -> dict:
    return {k: v for k, v in row.items() if k != key}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["dump", "load", "sync"])
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--apply", action="store_true", help="sync: DB에 저장")
    args = parser.parse_args()
    if args.action == "dump":
        run_db(_dump, commit=False)
    elif args.action == "load":
        run_db(lambda s: _load(s, args.force))
    else:
        report = run_db(_sync, commit=args.apply)
        print(
            f"{'저장함' if args.apply else '미리보기(저장 안 함, --apply로 저장)'}: "
            f"새 메뉴 {len(report['added'])}, 바꾼 메뉴 {len(report['updated'])}, "
            f"건너뜀 {len(report['skipped'])}, 장보기 판매 단위 바꾼 재료 {len(report['units'])}, "
            f"알레르기 표시를 더한 재료 {len(report['allergens'])}"
        )
        for key, title in (
            ("added", "새 메뉴"),
            ("updated", "바꾼 메뉴"),
            ("skipped", "건너뜀"),
            ("units", "판매 단위"),
            ("allergens", "알레르기 더함"),
        ):
            for name in report[key][:50]:
                print(f"  {title}: {name}")


if __name__ == "__main__":
    main()
