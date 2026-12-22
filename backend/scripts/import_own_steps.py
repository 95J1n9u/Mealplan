"""직접 작성·농식품부 메뉴의 만드는 순서를 넣어요: data/own_steps.csv (key = dishes.source_ref)

    uv run python -m scripts.import_own_steps            # 미리보기
    uv run python -m scripts.import_own_steps --apply    # 저장

식약처 레시피 메뉴는 원본 순서가 있어서 건드리지 않아요.
넣은 뒤 catalog_seed dump로 씨앗 파일을 고쳐요.
"""

import argparse
import sys

from sqlalchemy import delete, select

from app.ingest.loaders import _read_csv
from app.models import Dish, RecipeStep
from scripts._common import DATA_DIR, run_db

SOURCES = ("own", "mafra")


async def import_steps(session, rows: list[dict]) -> tuple[int, list[str]]:
    steps: dict[str, list[tuple[int, str]]] = {}
    for r in rows:
        steps.setdefault(r["key"], []).append((int(r["step_no"]), r["text"].strip()))
    dishes = (
        (
            await session.execute(
                select(Dish).where(Dish.source.in_(SOURCES), Dish.source_ref.in_(list(steps)))
            )
        )
        .scalars()
        .all()
    )
    found = {d.source_ref: d for d in dishes}
    missing = sorted(set(steps) - set(found))
    for key, items in steps.items():
        dish = found.get(key)
        if dish is None:
            continue
        await session.execute(delete(RecipeStep).where(RecipeStep.dish_id == dish.id))
        session.add_all(
            RecipeStep(dish_id=dish.id, step_no=i, text=t)
            for i, (_, t) in enumerate(sorted(items), start=1)
        )
    await session.flush()
    return len(found), missing


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="DB에 저장")
    args = parser.parse_args()
    rows = _read_csv(DATA_DIR / "own_steps.csv")
    done, missing = run_db(lambda s: import_steps(s, rows), commit=args.apply)
    print(f"{'저장함' if args.apply else '미리보기(저장 안 함)'}: 순서를 넣은 메뉴 {done}개")
    for key in missing:
        print(f"  메뉴를 찾지 못함: {key}")
    if missing:
        sys.exit(1)


if __name__ == "__main__":
    main()
