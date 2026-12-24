"""요리 영상 후보를 yt-dlp(비공식)로 미리 찾아 app/videos/seed_videos.csv에 저장해요 (손으로 한 번).

공식 검색은 하루 100번뿐이라 처음 채우기만 yt-dlp로 해요 (2026-12-21 사용자 결정).
yt-dlp는 유튜브 약관 밖의 방법이라 서버(운영)에서는 쓰지 않고, 여기서 찾은 영상 id 후보만 저장해요.
서버는 이 후보를 공식 API(videos.list, 50개에 1단위)로 확인해서 재생되는 영상만 붙여요.

uv run --with yt-dlp python -m scripts.prefill_videos              # 영상 없는 검수 메뉴 전부
uv run --with yt-dlp python -m scripts.prefill_videos --limit 20   # 20개만
uv run --with yt-dlp python -m scripts.prefill_videos --all        # 후보 있는 메뉴도 다시 찾기

yt-dlp는 앱 의존성에 넣지 않고 --with로만 써요. 막히지 않게 요청 사이를 쉬어요(--sleep, 기본 2초).
막히면(검색 실패가 이어지면) 멈추고 한참 뒤 다시 돌리면 이어서 해요 (찾은 메뉴는 건너뛰어요).
"""

import argparse
import csv
import sys
import time
from pathlib import Path

from sqlalchemy import select

from app.models import Dish, DishVideo
from app.videos.keys import needs_video, video_key
from app.videos.picker import score, search_query
from app.videos.sync import SEED_FILE, dish_foods, load_seed
from app.videos.youtube import VideoInfo
from scripts._common import run_db

CANDIDATES = 3


def ytdlp_search(query: str, n: int = 10) -> list[VideoInfo]:
    import yt_dlp  # uv run --with yt-dlp 로만 있어요

    opts = {"quiet": True, "no_warnings": True, "extract_flat": True, "skip_download": True}
    with yt_dlp.YoutubeDL(opts) as ydl:
        body = ydl.extract_info(f"ytsearch{n}:{query}", download=False)
    return [
        # 퍼가기·공개 여부는 서버가 공식 API로 다시 확인해요
        VideoInfo(
            e["id"],
            e.get("title") or "",
            e.get("channel") or "",
            int(e.get("duration") or 0),
            int(e.get("view_count") or 0),
            True,
            True,
            e.get("live_status") not in (None, "not_live", "was_live"),
        )
        for e in body.get("entries", [])
        if e.get("id")
    ]


def save_seed(path: Path, seed: dict[str, list[str]]) -> None:
    with path.open("w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow(["dish", "video_ids"])
        for name in sorted(seed):
            w.writerow([name, " ".join(seed[name])])


async def names_to_fill(session, include_seeded: bool, seed: dict) -> list[str]:
    have = set(
        await session.scalars(
            select(Dish.name_ko)
            .join(DishVideo, DishVideo.dish_id == Dish.id)
            .where(DishVideo.status == "ok")
        )
    )
    names = sorted(
        set(await session.scalars(select(Dish.name_ko).where(Dish.status == "reviewed")))
    )
    return [
        n for n in names if needs_video(n) and n not in have and (include_seeded or n not in seed)
    ]


async def foods_by_name(session) -> dict[str, tuple[str, ...]]:
    dishes = (await session.execute(select(Dish.id, Dish.name_ko))).all()
    by_id = await dish_foods(session, [i for i, _ in dishes])
    return {name: by_id[i] for i, name in dishes}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--sleep", type=float, default=2.0)
    a = ap.parse_args()
    seed = load_seed(SEED_FILE)
    names = run_db(lambda s: names_to_fill(s, a.all, seed), commit=False)
    foods = run_db(foods_by_name, commit=False)
    if a.limit:
        names = names[: a.limit]
    print(f"찾을 메뉴 {len(names)}개", flush=True)
    found = 0
    fails = 0
    # 비슷한 메뉴끼리 영상을 같이 쓰지 않아요: 다른 메뉴의 후보인 영상은 빼고 찾아요
    used = {i for ids in seed.values() for i in ids}
    for i, name in enumerate(names, 1):
        key = video_key(name)
        scored = []
        try:
            # 꾸밈말을 뺀 이름으로 먼저 찾고, 맞는 게 없으면 메뉴 이름 그대로 한 번 더 찾아요
            for query in dict.fromkeys((search_query(key), f"{name} 만들기")):
                scored = sorted(
                    (
                        (s, v)
                        for v in ytdlp_search(query)
                        if (v.id not in used or v.id in seed.get(name, ()))
                        and (s := score(key, name, v, foods=foods.get(name, ()))) is not None
                    ),
                    key=lambda t: -t[0],
                )
                if scored:
                    break
                time.sleep(a.sleep)
        except Exception as e:  # noqa: BLE001
            fails += 1
            print(f"  [{i}] {name}: 검색 실패 {e}", file=sys.stderr, flush=True)
            if fails >= 5:
                print("검색 실패가 이어져서 멈춰요. 한참 뒤 다시 돌려 주세요.", flush=True)
                break
            time.sleep(60)
            continue
        fails = 0
        ids = [v.id for _, v in scored[:CANDIDATES]]
        if ids:
            seed[name] = ids
            used.update(ids)
            found += 1
            print(f"  [{i}] {name}: {scored[0][1].title}", flush=True)
        else:
            print(f"  [{i}] {name}: 맞는 영상 없음", flush=True)
        if i % 20 == 0:
            save_seed(SEED_FILE, seed)
        time.sleep(a.sleep)
    save_seed(SEED_FILE, seed)
    print(f"후보를 찾은 메뉴 {found}/{len(names)}개 → {SEED_FILE}")


if __name__ == "__main__":
    main()
