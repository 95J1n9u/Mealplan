"""메뉴 요리 영상(유튜브) 손으로 채우기·점검·고정. 키는 backend/.env의 YOUTUBE_API_KEY.

uv run python -m scripts.sync_videos --status                 # 영상 붙은 메뉴 수 (키 필요 없음)
uv run python -m scripts.sync_videos --dry-run --limit 5      # 5개 찾아 보여주기만 (저장 안 함)
uv run python -m scripts.sync_videos --dish 김치찌개 --dry-run  # 한 메뉴만 찾아보기
uv run python -m scripts.sync_videos --limit 50               # 50개 찾아서 저장
uv run python -m scripts.sync_videos --recheck                # 붙은 영상이 아직 볼 수 있는지 점검
uv run python -m scripts.sync_videos --pin 김치찌개 --video VIDEO_ID   # 사람이 고른 영상으로 고정
uv run python -m scripts.sync_videos --unpin 김치찌개          # 고정 풀고 다시 찾기

서버(Render)는 키가 있으면 같은 일을 매일 스스로 해요. 이 스크립트는 처음 확인과 손 고치기용이에요.
"""

import argparse
import sys
from datetime import UTC, datetime

from sqlalchemy import func, select

from app.config import get_settings
from app.models import Dish, DishVideo
from app.videos.sync import (
    SyncReport,
    dishes_to_search,
    fill_missing,
    pin_video,
    quota_day_start,
    recheck,
    search_dish,
)
from app.videos.youtube import YouTubeApi
from scripts._common import run_db


def _youtube() -> YouTubeApi:
    key = get_settings().youtube_api_key
    if key is None or not key.get_secret_value():
        sys.exit("YOUTUBE_API_KEY가 없어요. backend/.env에 넣어 주세요.")
    return YouTubeApi(key.get_secret_value())


async def _dish(session, name: str) -> Dish:
    rows = list(
        (
            await session.scalars(
                select(Dish).where(Dish.status == "reviewed", Dish.name_ko == name)
            )
        ).all()
    ) or list(
        (
            await session.scalars(
                select(Dish)
                .where(Dish.status == "reviewed", Dish.name_ko.contains(name))
                .order_by(func.length(Dish.name_ko))
                .limit(5)
            )
        ).all()
    )
    if not rows:
        sys.exit(f"검수된 메뉴 '{name}'를 찾지 못했어요")
    if len(rows) > 1 and rows[0].name_ko != name:
        print("여러 메뉴가 맞아요, 가장 짧은 이름을 써요:", ", ".join(r.name_ko for r in rows))
    return rows[0]


def _print_picks(report: SyncReport) -> None:
    for name, v in report.picks:
        if v is None:
            print(f"  {name}: 맞는 영상 없음")
        else:
            print(
                f"  {name}: {v.title} / {v.channel} / {v.duration_s // 60}분 {v.duration_s % 60}초"
                f" / 조회 {v.view_count:,} / https://youtu.be/{v.id}"
            )


async def status(session) -> None:
    reviewed = await session.scalar(select(func.count()).where(Dish.status == "reviewed"))
    rows = (
        await session.execute(
            select(DishVideo.status, DishVideo.source, func.count()).group_by(
                DishVideo.status, DishVideo.source
            )
        )
    ).all()
    done = sum(n for st, _, n in rows if st == "ok")
    today = await session.scalar(
        select(func.count()).where(DishVideo.searched_at >= quota_day_start(datetime.now(UTC)))
    )
    print(f"검수된 메뉴 {reviewed}개 중 영상 {done}개")
    for st, src, n in sorted(rows):
        print(f"  {st} ({src}): {n}")
    print(f"오늘(태평양 시간) 검색 {today}번")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--status", action="store_true")
    ap.add_argument("--dry-run", action="store_true", help="찾기만 하고 저장하지 않아요")
    ap.add_argument("--limit", type=int, default=5)
    ap.add_argument("--dish", help="이 메뉴만 찾아요 (영상이 있어도 다시 찾아요)")
    ap.add_argument("--recheck", action="store_true")
    ap.add_argument("--pin", help="고정할 메뉴 이름 (--video와 같이)")
    ap.add_argument("--video", help="유튜브 영상 id (youtu.be/ 뒤 11글자)")
    ap.add_argument("--unpin", help="고정을 풀 메뉴 이름")
    a = ap.parse_args()

    if a.status:
        run_db(status, commit=False)
        return

    if a.unpin:

        async def unpin(session):
            d = await _dish(session, a.unpin)
            row = await session.get(DishVideo, d.id)
            if row is None:
                sys.exit("영상이 없는 메뉴예요")
            row.source, row.status = "auto", "reported"
            print(f"{d.name_ko}: 고정을 풀었어요. 다음 채우기에서 다른 영상을 찾아요")

        run_db(unpin, commit=not a.dry_run)
        return

    yt = _youtube()

    if a.pin:
        if not a.video:
            sys.exit("--video 영상 id가 필요해요")

        async def pin(session):
            d = await _dish(session, a.pin)
            infos = await yt.details([a.video])
            if not infos:
                sys.exit("그 영상을 찾지 못했어요 (지워졌거나 비공개)")
            if not infos[0].embeddable:
                print("주의: 앱 안에서 재생이 막힌 영상이에요")
            await pin_video(session, d.id, infos[0])
            print(f"{d.name_ko}: {infos[0].title} 로 고정했어요")

        run_db(pin, commit=not a.dry_run)
        return

    async def work(session):
        report = SyncReport()
        if a.recheck:
            if a.dry_run:
                sys.exit("점검은 미리보기 없이 해요 (1단위씩이라 싸요)")
            await recheck(session, yt, report=report)
        elif a.dish:
            d = await _dish(session, a.dish)
            await search_dish(session, yt, d, datetime.now(UTC), report)
        elif a.dry_run:
            # 미리보기는 commit 없이 한 번에 (끝에 되돌려요)
            now = datetime.now(UTC)
            for d in await dishes_to_search(session, a.limit, now):
                await search_dish(session, yt, d, now, report)
        else:
            await fill_missing(session, yt, limit=a.limit, report=report)
        _print_picks(report)
        print(report.line() + (" (미리보기, 저장 안 함)" if a.dry_run else ""))

    run_db(work, commit=not a.dry_run)


if __name__ == "__main__":
    main()
