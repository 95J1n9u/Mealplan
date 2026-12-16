"""메뉴 늘리기: 넣은 draft 메뉴(source=own, key 접두어)를 검수 시트로 내보내요.

    cd backend
    uv run python ../data/menu_expansion/review_batch.py own-ex-sp- own-ex-st- > ../data/review/dishes_ex_01.csv
    uv run python -m scripts.apply_review ../data/review/dishes_ex_01.csv --apply

시트의 status는 reviewed예요. apply_review가 check_dish() 기준을 다시 보고, 못 넘으면 draft로 둬요.
portion 범위는 역할별 기본값이에요.
"""

import asyncio
import csv
import sys

from sqlalchemy import select

from app.db import SessionLocal
from app.models import Dish

PORTION = {
    "staple": (0.5, 2.0),
    "soup": (0.5, 1.5),
    "main": (0.5, 2.0),
    "side": (0.5, 1.5),
    "one_dish": (0.7, 1.5),
    "snack": (0.5, 2.0),
}
CHECK = "검수(Claude): 흔한 가정식 1인분 재료·g 확인, 영양은 foods 100g당 값으로 계산"


async def main(prefixes: list[str]) -> None:
    async with SessionLocal() as s:
        rows = (await s.execute(select(Dish).where(Dish.source == "own"))).scalars().all()
    out = csv.writer(sys.stdout)
    out.writerow(
        [
            "dish_id",
            "name_ko",
            "status",
            "slot_role",
            "cuisine",
            "serving_g",
            "portion_min",
            "portion_max",
            "prep_minutes",
            "tags",
            "review_note",
            "source_ref",
        ]
    )
    for d in sorted(rows, key=lambda d: d.source_ref or ""):
        if d.status != "draft" or not any((d.source_ref or "").startswith(p) for p in prefixes):
            continue
        lo, hi = PORTION.get(d.slot_role or "", (0.5, 1.5))
        note = d.review_note or ""
        if CHECK not in note:
            note = f"{note}; {CHECK}" if note else CHECK
        out.writerow(
            [
                d.id,
                d.name_ko,
                "reviewed",
                d.slot_role,
                d.cuisine,
                "",
                lo,
                hi,
                d.prep_minutes or "",
                ",".join(d.tags or []),
                note,
                d.source_ref,
            ]
        )


if __name__ == "__main__":
    asyncio.run(main(sys.argv[1:]))
