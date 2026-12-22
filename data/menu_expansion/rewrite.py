"""영상에 맞춰 검수 끝난 메뉴의 재료를 고쳐요 (메뉴 이름·역할은 그대로).

    cd backend
    uv run python ../data/menu_expansion/rewrite.py ../data/menu_expansion/rewrites/01.txt [--desc 설명파일.csv] [--apply]

한 줄 형식: 메뉴 이름|출처(own·mafra)|영상 id|재료1 g, 재료2 g, ...
- 재료 이름은 gen.py의 ALIASES 짧은 이름이나 foods.name_ko 그대로 써요. g은 1인분.
- 미리보기는 영상 설명란 재료와 맞는 정도(0~1)를 보여줘요.
- --apply: DB 재료 바꾸기(검수 기준 다시 확인), own_dish_ingredients.csv 고치기, 영상 고정(pinned_videos.csv).
"""

import asyncio
import csv
import sys
from pathlib import Path

from sqlalchemy import select

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from gen import ALIASES  # noqa: E402

from app.db import SessionLocal  # noqa: E402
from app.models import Dish, Food  # noqa: E402
from app.videos.recipe_match import recipe_match  # noqa: E402

DATA = HERE.parent
PIN = Path(__file__).resolve().parents[2] / "backend/app/videos/pinned_videos.csv"


def parse(path: Path):
    out = []
    for n, raw in enumerate(open(path, encoding="utf-8"), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        name, source, vid, ings = (p.strip() for p in line.split("|"))
        items = []
        for it in ings.split(", "):
            it = it.strip()
            if not it:
                continue
            food, _, g = it.rpartition(" ")
            items.append((ALIASES.get(food.strip(), food.strip()), float(g)))
        out.append((n, name, source, vid, items))
    return out


async def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    desc_path = None
    if "--desc" in args:
        i = args.index("--desc")
        desc_path = Path(args[i + 1])
        del args[i : i + 2]
    args = [a for a in args if a != "--apply"]
    rows = parse(Path(args[0]))
    descs: dict[str, str] = {}
    if desc_path:
        for r in csv.DictReader(open(desc_path, encoding="utf-8-sig")):
            descs[r["video_id"]] = r["description"]
    errors = []
    async with SessionLocal() as s:
        foods = {
            f.name_ko: f for f in (await s.execute(select(Food))).scalars().all()
        }
        plan = []
        for n, name, source, vid, items in rows:
            d = (
                (
                    await s.execute(
                        select(Dish).where(
                            Dish.name_ko == name, Dish.source == source, Dish.status == "reviewed"
                        )
                    )
                )
                .scalars()
                .all()
            )
            if len(d) != 1:
                errors.append(f"{n}: {name}({source}) 메뉴가 {len(d)}개")
                continue
            bad = [f for f, _ in items if f not in foods]
            if bad:
                errors.append(f"{n}: {name} foods에 없는 재료 {bad}")
                continue
            main_foods = tuple(
                f for f, _ in sorted(items, key=lambda x: -x[1]) if not foods[f].is_pantry
            )
            m = recipe_match(descs[vid], main_foods) if vid in descs else None
            plan.append((d[0], vid, items, m))
            ms = "설명 없음" if m is None else f"{m:.2f}"
            print(f"{name:<14} {vid}  맞음 {ms}")
        if errors:
            print("\n".join(errors))
            sys.exit(1)
        if not apply:
            return
        import tempfile

        from app.ingest.loaders import apply_review

        tmp = Path(tempfile.mkdtemp())
        dcols = ["dish_id", "status", "slot_role", "cuisine", "serving_g", "portion_min",
                 "portion_max", "prep_minutes", "tags", "review_note"]
        with open(tmp / "d.csv", "w", encoding="utf-8", newline="") as fh:
            w = csv.writer(fh)
            w.writerow(dcols)
            for d, vid, _, _ in plan:
                note = (d.review_note or "").split(" / 영상 설명란")[0]
                note = (note + f" / 영상 설명란 재료에 맞춤({vid})").strip(" /")
                fmt = lambda v: "" if v is None else f"{v:g}"  # noqa: E731
                w.writerow([d.id, "reviewed", d.slot_role, d.cuisine, "", fmt(d.portion_min),
                            fmt(d.portion_max), d.prep_minutes or "", ",".join(d.tags or []), note])
        with open(tmp / "i.csv", "w", encoding="utf-8", newline="") as fh:
            w = csv.writer(fh)
            w.writerow(["dish_id", "food_name", "grams_per_serving", "raw_text"])
            for d, _, items, _ in plan:
                for f, g in items:
                    w.writerow([d.id, f, f"{g:g}", f"{f.split('_')[0]} {g:g}g"])
        own_edit = {d.source_ref: items for d, _, items, _ in plan if d.source == "own"}
        for d, *_ in plan:
            d.serving_g = None
        await s.flush()
        rep = await apply_review(s, tmp / "d.csv", tmp / "i.csv")
        for _, nm, probs in rep.kept_draft:
            errors.append(f"{nm}: {'; '.join(probs)}")
        errors += rep.errors
        if errors:
            print("\n".join(errors))
            sys.exit(1)
        await s.commit()
    if own_edit:
        p = DATA / "own_dish_ingredients.csv"
        old = list(csv.reader(open(p, encoding="utf-8")))
        head, body = old[0], [r for r in old[1:] if r[0] not in own_edit]
        for key, items in own_edit.items():
            body += [[key, f, f"{g:g}", ""] for f, g in items]
        with open(p, "w", encoding="utf-8", newline="") as fh:
            csv.writer(fh, lineterminator="\n").writerows([head, *body])
    pins = list(csv.reader(open(PIN, encoding="utf-8")))
    have = {r[0] for r in pins[1:]}
    names = [d.name_ko for d, *_ in plan]
    with open(PIN, "a", encoding="utf-8", newline="") as fh:
        w = csv.writer(fh, lineterminator="\n")
        for d, vid, _, _ in plan:
            key = d.name_ko if names.count(d.name_ko) == 1 else f"{d.name_ko}@{d.source}"
            if key not in have:
                w.writerow([key, vid, "레시피를 영상 설명란 재료에 맞춤"])
    print(f"저장함: 메뉴 {len(plan)}개")


asyncio.run(main())
