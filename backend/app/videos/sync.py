"""메뉴 요리 영상 채우기와 점검.

- fill_missing: 영상이 없는 메뉴(새로 들어온 메뉴 포함), 신고됐거나 사라진 영상,
  30일 전에 못 찾은 메뉴를 다시 찾아요. 메뉴 하나에 검색 1번(100단위) + 영상 정보 1번(1단위).
- recheck: 붙어 있는 영상이 아직 볼 수 있는지 7일마다 확인해요 (50개 묶음에 1단위).
- 사람이 고른 영상(source=manual)은 신고가 와도 자동으로 바꾸지 않아요.
  영상이 사라졌을 때만 다시 찾아요.
- 하루 검색 수는 searched_at으로 세요. 할당량은 태평양 시간 자정에 다시 채워져요.
"""

import asyncio
import logging
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from zoneinfo import ZoneInfo

from sqlalchemy import and_, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import Dish, DishVideo
from app.videos.picker import pick_video, search_query
from app.videos.youtube import QuotaExceeded, VideoInfo, YouTube, YouTubeError

log = logging.getLogger(__name__)

RETRY_NONE_AFTER = timedelta(days=30)
RECHECK_AFTER = timedelta(days=7)
QUOTA_TZ = ZoneInfo("America/Los_Angeles")


def quota_day_start(now: datetime) -> datetime:
    """할당량 하루의 시작(태평양 시간 자정)."""
    local = now.astimezone(QUOTA_TZ)
    return local.replace(hour=0, minute=0, second=0, microsecond=0)


@dataclass
class SyncReport:
    searched: int = 0
    found: int = 0
    none: int = 0
    checked: int = 0
    gone: int = 0
    quota_hit: bool = False
    picks: list[tuple[str, VideoInfo | None]] = field(default_factory=list)

    def line(self) -> str:
        return (
            f"검색 {self.searched}개(찾음 {self.found}, 없음 {self.none}), "
            f"점검 {self.checked}개(사라짐 {self.gone})"
            + (", 할당량 다 씀" if self.quota_hit else "")
        )


def _needs_search(now: datetime):
    """다시 찾아야 하는 영상 줄 조건 (줄이 없는 메뉴는 따로)."""
    return or_(
        DishVideo.status == "gone",
        and_(DishVideo.status == "reported", DishVideo.source == "auto"),
        and_(DishVideo.status == "none", DishVideo.searched_at < now - RETRY_NONE_AFTER),
    )


async def dishes_to_search(session: AsyncSession, limit: int, now: datetime) -> list[Dish]:
    """영상이 필요한 검수 메뉴. 줄이 아예 없는 메뉴(새 메뉴)를 먼저, 그다음 다시 찾을 메뉴."""
    stmt = (
        select(Dish)
        .outerjoin(DishVideo, DishVideo.dish_id == Dish.id)
        .where(Dish.status == "reviewed")
        .where(or_(DishVideo.dish_id.is_(None), _needs_search(now)))
        .order_by(DishVideo.dish_id.is_not(None), Dish.id)
        .limit(limit)
    )
    return list((await session.scalars(stmt)).all())


async def searches_today(session: AsyncSession, now: datetime) -> int:
    n = await session.scalar(
        select(func.count()).where(DishVideo.searched_at >= quota_day_start(now))
    )
    return int(n or 0)


async def search_dish(
    session: AsyncSession, yt: YouTube, dish: Dish, now: datetime, report: SyncReport
) -> VideoInfo | None:
    """메뉴 하나의 영상을 찾아 저장해요. 할당량 오류는 위로 올려요."""
    row = await session.get(DishVideo, dish.id)
    rejected = set(row.rejected_ids or []) if row else set()
    if row and row.youtube_id and row.status in ("reported", "gone"):
        rejected.add(row.youtube_id)
    ids = await yt.search(search_query(dish.name_ko))
    infos = await yt.details(ids) if ids else []
    best = pick_video(dish.name_ko, infos, frozenset(rejected))
    report.searched += 1
    report.picks.append((dish.name_ko, best))
    if row is None:
        row = DishVideo(dish_id=dish.id)
        session.add(row)
    row.rejected_ids = sorted(rejected)
    row.searched_at = now
    row.checked_at = now
    row.source = "auto"
    if best is None:
        report.none += 1
        row.status = "none"
        row.youtube_id = row.title = row.channel = None
        row.duration_s = row.view_count = None
    else:
        report.found += 1
        row.status = "ok"
        row.youtube_id = best.id
        row.title = best.title[:300]
        row.channel = best.channel[:200]
        row.duration_s = best.duration_s
        row.view_count = best.view_count
    return best


async def fill_missing(
    session: AsyncSession,
    yt: YouTube,
    *,
    limit: int,
    now: datetime | None = None,
    report: SyncReport | None = None,
) -> SyncReport:
    """영상이 필요한 메뉴를 limit개까지 찾아요. 메뉴마다 commit 해서 중간에 멈춰도 남아요."""
    now = now or datetime.now(UTC)
    report = report or SyncReport()
    for dish in await dishes_to_search(session, limit, now):
        try:
            await search_dish(session, yt, dish, now, report)
        except QuotaExceeded:
            report.quota_hit = True
            break
        except YouTubeError as e:
            log.warning("영상 찾기 실패 (메뉴 %d): %s", dish.id, e)
            break
        await session.commit()
    return report


async def recheck(
    session: AsyncSession,
    yt: YouTube,
    *,
    limit: int = 500,
    now: datetime | None = None,
    report: SyncReport | None = None,
) -> SyncReport:
    """붙은 영상이 아직 공개·퍼가기 되는지 확인해요.

    사라진 영상은 gone → 다음 채우기에서 다시 찾아요.
    """
    now = now or datetime.now(UTC)
    report = report or SyncReport()
    rows = list(
        (
            await session.scalars(
                select(DishVideo)
                .where(DishVideo.status == "ok", DishVideo.youtube_id.is_not(None))
                .where(
                    or_(
                        DishVideo.checked_at.is_(None),
                        DishVideo.checked_at < now - RECHECK_AFTER,
                    )
                )
                .order_by(DishVideo.checked_at.nulls_first())
                .limit(limit)
            )
        ).all()
    )
    for start in range(0, len(rows), 50):
        chunk = rows[start : start + 50]
        try:
            infos = {v.id: v for v in await yt.details([r.youtube_id for r in chunk])}
        except QuotaExceeded:
            report.quota_hit = True
            break
        except YouTubeError as e:
            log.warning("영상 점검 실패: %s", e)
            break
        for r in chunk:
            report.checked += 1
            r.checked_at = now
            v = infos.get(r.youtube_id)
            if v is None or not v.embeddable or not v.public:
                report.gone += 1
                r.status = "gone"
                r.rejected_ids = sorted({*(r.rejected_ids or []), r.youtube_id})
            elif v.view_count:
                r.view_count = v.view_count
        await session.commit()
    return report


async def daily_sync(
    session: AsyncSession, yt: YouTube, *, daily_searches: int, now: datetime | None = None
) -> SyncReport:
    """하루 몫: 점검 먼저(싸요), 오늘 남은 검색 수만큼 채우기."""
    now = now or datetime.now(UTC)
    report = await recheck(session, yt, now=now)
    if report.quota_hit:
        return report
    left = daily_searches - await searches_today(session, now)
    if left > 0:
        await fill_missing(session, yt, limit=left, now=now, report=report)
    return report


async def pin_video(session: AsyncSession, dish_id: int, info: VideoInfo) -> None:
    """사람이 고른 영상으로 고정해요 (자동으로 바꾸지 않음)."""
    row = await session.get(DishVideo, dish_id)
    if row is None:
        row = DishVideo(dish_id=dish_id)
        session.add(row)
    row.source = "manual"
    row.status = "ok"
    row.youtube_id = info.id
    row.title = info.title[:300]
    row.channel = info.channel[:200]
    row.duration_s = info.duration_s
    row.view_count = info.view_count
    row.checked_at = datetime.now(UTC)


async def run_forever(session_factory, yt: YouTube, *, daily_searches: int, every_s: int) -> None:
    """서버 안에서 도는 영상 채우기. 한 시간마다 깨어나 오늘 몫이 남았으면 해요.

    할당량에 걸리면 다음 태평양 자정까지 쉬어요. 서버가 잠들면(무료 호스팅) 깨어난 뒤 이어서 해요.
    """
    resume_at: datetime | None = None
    while True:
        now = datetime.now(UTC)
        if resume_at is None or now >= resume_at:
            try:
                async with session_factory() as session:
                    report = await daily_sync(session, yt, daily_searches=daily_searches, now=now)
                if report.searched or report.checked:
                    log.warning("요리 영상: %s", report.line())
                if report.quota_hit:
                    resume_at = quota_day_start(now) + timedelta(days=1, minutes=5)
            except Exception:  # noqa: BLE001 — 영상은 부가 기능이라 서버를 멈추지 않아요
                log.exception("요리 영상 채우기 실패")
        await asyncio.sleep(every_s)
