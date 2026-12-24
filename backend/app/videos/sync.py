"""메뉴 요리 영상 채우기와 점검.

- 유튜브 검색은 하루 100번뿐이라 하루 90번까지 써요. 메뉴마다 따로 찾아요(keys.video_key).
  이름이 똑같은 메뉴만 결과를 같이 쓰고, 30일 안에 찾은 결과는 검색 없이 그대로 써요.
- fill_missing: 영상이 없는 메뉴(새 메뉴 포함), 신고됐거나 사라진 영상,
  30일 전에 못 찾은 메뉴를 찾아요.
  '사과 한 개'처럼 그냥 먹는 것은 찾지 않아요.
- recheck: 붙어 있는 영상이 아직 볼 수 있는지 7일마다 확인하고 제목·채널을 새로 받아요
  (YouTube API 약관: 받은 정보는 30일 안에 새로 고쳐요). 50개 묶음에 1단위.
- 사람이 고른 영상(source=manual)은 신고가 와도 자동으로 바꾸지 않아요.
  영상이 사라졌을 때만 다시 찾아요.
- 하루 검색 수는 오늘(태평양 시간) searched_at이 있는 검색 열쇠 수로 세요.
"""

import asyncio
import csv
import logging
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

from sqlalchemy import String, and_, cast, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import Dish, DishIngredient, DishVideo, Food, RecipeStep
from app.videos.keys import needs_video, video_key
from app.videos.picker import pick_video, search_query, wrong_dish
from app.videos.youtube import QuotaExceeded, VideoInfo, YouTube, YouTubeError

log = logging.getLogger(__name__)

RETRY_NONE_AFTER = timedelta(days=30)
REUSE_WITHIN = timedelta(days=30)
RECHECK_AFTER = timedelta(days=7)
QUOTA_TZ = ZoneInfo("America/Los_Angeles")
# 미리 찾아 둔 영상 후보 (scripts/prefill_videos.py가 만들어요): 메뉴 이름 → 영상 id 후보들
SEED_FILE = Path(__file__).with_name("seed_videos.csv")
# 레시피 재료를 이 영상 설명란에 맞춰 썼어요. 메뉴에 이 영상을 고정해요 (source=manual)
PIN_FILE = Path(__file__).with_name("pinned_videos.csv")


def quota_day_start(now: datetime) -> datetime:
    """할당량 하루의 시작(태평양 시간 자정)."""
    local = now.astimezone(QUOTA_TZ)
    return local.replace(hour=0, minute=0, second=0, microsecond=0)


@dataclass
class SyncReport:
    searched: int = 0  # 실제 유튜브 검색 수
    reused: int = 0  # 같은 열쇠의 결과를 검색 없이 쓴 메뉴 수
    seeded: int = 0  # 미리 찾아 둔 후보로 붙인 메뉴 수
    dropped: int = 0  # 지금 기준으로 다른 요리 영상이라 내린 수
    pinned: int = 0  # 레시피 기준 영상(pinned_videos.csv)으로 고정한 수
    rematched: int = 0  # 설명란 재료가 더 맞는 후보로 바꾼 수
    found: int = 0
    none: int = 0
    checked: int = 0
    gone: int = 0
    quota_hit: bool = False
    picks: list[tuple[str, str, VideoInfo | None]] = field(default_factory=list)

    def line(self) -> str:
        return (
            f"검색 {self.searched}번, 찾음 {self.found}개, 없음 {self.none}개"
            f"(검색 없이 같이 쓴 메뉴 {self.reused}개, 미리 찾은 후보 {self.seeded}개), "
            f"점검 {self.checked}개(사라짐 {self.gone}, 다른 요리라 내림 {self.dropped})"
            + (f", 레시피 기준 영상 고정 {self.pinned}개" if self.pinned else "")
            + (f", 재료가 더 맞는 영상으로 바꿈 {self.rematched}개" if self.rematched else "")
            + (", 할당량 다 씀" if self.quota_hit else "")
        )


def _needs_search(now: datetime):
    """다시 찾아야 하는 영상 줄 조건 (줄이 없는 메뉴는 따로)."""
    return or_(
        DishVideo.status == "gone",
        and_(DishVideo.status == "reported", DishVideo.source == "auto"),
        and_(DishVideo.status == "none", DishVideo.searched_at < now - RETRY_NONE_AFTER),
    )


async def dishes_to_search(
    session: AsyncSession, now: datetime, *, include_none: bool = False
) -> list[Dish]:
    """영상이 필요한 검수 메뉴. include_none이면 얼마 전 찾았는데 없던 메뉴도 넣어요."""
    need = _needs_search(now)
    if include_none:
        need = or_(need, DishVideo.status == "none")
    stmt = (
        select(Dish)
        .outerjoin(DishVideo, DishVideo.dish_id == Dish.id)
        .where(Dish.status == "reviewed")
        .where(or_(DishVideo.dish_id.is_(None), need))
        .order_by(Dish.id)
    )
    return [d for d in (await session.scalars(stmt)).all() if needs_video(d.name_ko)]


def plan_groups(dishes: list[Dish]) -> list[tuple[str, list[Dish]]]:
    """검색어가 같은 메뉴(이름이 같은 메뉴)끼리만 묶어요."""
    groups: dict[str, list[Dish]] = {}
    for d in dishes:
        groups.setdefault(video_key(d.name_ko), []).append(d)
    return sorted(groups.items(), key=lambda kv: (-len(kv[1]), kv[1][0].id))


async def searches_today(session: AsyncSession, now: datetime) -> int:
    n = await session.scalar(
        select(
            func.count(
                func.distinct(func.coalesce(DishVideo.search_key, cast(DishVideo.dish_id, String)))
            )
        ).where(DishVideo.searched_at >= quota_day_start(now))
    )
    return int(n or 0)


async def _row(session: AsyncSession, dish_id: int) -> tuple[DishVideo | None, set[str]]:
    """메뉴의 영상 줄(없으면 None)과 다시 고르지 않을 영상 id."""
    row = await session.get(DishVideo, dish_id)
    if row is None:
        return None, set()
    rejected = set(row.rejected_ids or [])
    if row.youtube_id and row.status in ("reported", "gone"):
        rejected.add(row.youtube_id)
    return row, rejected


def _save(
    session: AsyncSession,
    dish_id: int,
    row: DishVideo | None,
    key: str,
    rejected: set[str],
    v: VideoInfo | None,
    searched_at: datetime | None,
    checked_at: datetime | None = None,
) -> None:
    if row is None:
        row = DishVideo(dish_id=dish_id)
        session.add(row)
    row.search_key = key
    row.rejected_ids = sorted(rejected)
    row.searched_at = searched_at
    row.checked_at = checked_at or searched_at
    row.source = "auto"
    if v is None:
        row.status = "none"
        row.youtube_id = row.title = row.channel = None
        row.duration_s = row.view_count = None
    else:
        row.status = "ok"
        row.youtube_id = v.id
        row.title = v.title[:300]
        row.channel = v.channel[:200]
        row.duration_s = v.duration_s
        row.view_count = v.view_count


async def _reuse(
    session: AsyncSession, key: str, dish: Dish, now: datetime, report: SyncReport
) -> bool:
    """같은 열쇠로 30일 안에 찾은 결과가 있으면 검색 없이 써요. 썼으면 True."""
    row, rejected = await _row(session, dish.id)
    others = (
        await session.scalars(
            select(DishVideo)
            .where(
                DishVideo.search_key == key,
                DishVideo.dish_id != dish.id,
                DishVideo.searched_at >= now - REUSE_WITHIN,
                DishVideo.status.in_(("ok", "none")),
            )
            .order_by(DishVideo.searched_at.desc())
        )
    ).all()
    if not others:
        return False
    for o in others:
        if o.status == "ok" and o.youtube_id not in rejected:
            v = VideoInfo(
                o.youtube_id, o.title or "", o.channel or "", o.duration_s or 0,
                o.view_count or 0, True, True,
            )  # fmt: skip
            _save(session, dish.id, row, key, rejected, v, o.searched_at)
            report.reused += 1
            report.found += 1
            report.picks.append((dish.name_ko, key, v))
            return True
    if all(o.status == "none" for o in others):
        _save(session, dish.id, row, key, rejected, None, others[0].searched_at)
        report.reused += 1
        report.none += 1
        report.picks.append((dish.name_ko, key, None))
        return True
    return False  # 같은 열쇠 영상이 이 메뉴에서 신고됐어요 → 다시 찾아요


async def dish_foods(session: AsyncSession, dish_ids: list[int]) -> dict[int, tuple[str, ...]]:
    """메뉴마다 재료 이름, 많이 든 것부터 (양념 빼고). 영상 제목과 재료를 맞춰 볼 때 써요."""
    out: dict[int, list[str]] = {i: [] for i in dish_ids}
    for start in range(0, len(dish_ids), 500):
        rows = await session.execute(
            select(DishIngredient.dish_id, Food.name_ko)
            .join(Food, Food.id == DishIngredient.food_id)
            .where(
                DishIngredient.dish_id.in_(dish_ids[start : start + 500]),
                Food.is_pantry.is_(False),
            )
            .order_by(DishIngredient.dish_id, DishIngredient.grams_per_serving.desc())
        )
        for dish_id, name in rows:
            out[dish_id].append(name)
    return {k: tuple(v) for k, v in out.items()}


async def audit_existing(session: AsyncSession, report: SyncReport | None = None) -> SyncReport:
    """붙은 자동 영상을 지금 기준으로 다시 봐요 (API 안 씀).

    다른 요리 영상이면 내리고 다시 찾게 해요.
    """
    report = report or SyncReport()
    rows = (
        await session.execute(
            select(DishVideo, Dish.name_ko)
            .join(Dish, Dish.id == DishVideo.dish_id)
            .where(DishVideo.status == "ok", DishVideo.source == "auto")
        )
    ).all()
    foods = await dish_foods(session, [r.dish_id for r, _ in rows])
    for r, name in rows:
        if not r.youtube_id:
            continue
        title = r.title or ""
        if not needs_video(name) or wrong_dish(video_key(name), name, title, foods[r.dish_id]):
            r.status = "reported"
            r.rejected_ids = sorted({*(r.rejected_ids or []), r.youtube_id})
            report.dropped += 1
    await session.commit()
    return report


async def search_group(
    session: AsyncSession,
    yt: YouTube,
    key: str,
    dishes: list[Dish],
    now: datetime,
    report: SyncReport,
) -> None:
    """열쇠 하나를 검색해서 묶인 메뉴마다 영상을 골라 저장해요. 할당량 오류는 위로 올려요."""
    ids = await yt.search(search_query(key))
    infos = await yt.details(ids) if ids else []
    report.searched += 1
    foods = await dish_foods(session, [d.id for d in dishes])
    for d in dishes:
        row, rejected = await _row(session, d.id)
        best = pick_video(key, d.name_ko, infos, frozenset(rejected), foods[d.id])
        _save(session, d.id, row, key, rejected, best, now)
        report.picks.append((d.name_ko, key, best))
        if best is None:
            report.none += 1
        else:
            report.found += 1


async def fill_missing(
    session: AsyncSession,
    yt: YouTube,
    *,
    limit: int,
    now: datetime | None = None,
    report: SyncReport | None = None,
    commit: bool = True,
) -> SyncReport:
    """영상이 필요한 메뉴를 검색 limit번 안에서 채워요.

    열쇠마다 commit 해서 중간에 멈춰도 남아요.
    """
    now = now or datetime.now(UTC)
    report = report or SyncReport()
    searches = 0
    for key, dishes in plan_groups(await dishes_to_search(session, now)):
        left = [d for d in dishes if not await _reuse(session, key, d, now, report)]
        if left:
            if searches >= limit:
                continue  # 검색 없이 쓸 수 있는 메뉴는 계속 채워요
            try:
                await search_group(session, yt, key, left, now, report)
                searches += 1
            except QuotaExceeded:
                report.quota_hit = True
                break
            except YouTubeError as e:
                log.warning("영상 찾기 실패 (열쇠 %s): %s", key, e)
                break
        if commit:
            await session.commit()
        else:
            await session.flush()
    return report


async def recheck(
    session: AsyncSession,
    yt: YouTube,
    *,
    limit: int = 500,
    now: datetime | None = None,
    report: SyncReport | None = None,
) -> SyncReport:
    """붙은 영상이 아직 공개·퍼가기 되는지 확인하고 제목·채널·조회수를 새로 받아요.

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
            infos = {v.id: v for v in await yt.details(list({r.youtube_id for r in chunk}))}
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
            else:
                r.title = v.title[:300]
                r.channel = v.channel[:200]
                r.duration_s = v.duration_s
                r.view_count = v.view_count
        await session.commit()
    return report


def load_seed(path: Path = SEED_FILE) -> dict[str, list[str]]:
    if not path.exists():
        return {}
    with path.open(encoding="utf-8") as f:
        return {r["dish"]: [i for i in r["video_ids"].split() if i] for r in csv.DictReader(f)}


def load_pins(path: Path = PIN_FILE) -> dict[str, str]:
    if not path.exists():
        return {}
    with path.open(encoding="utf-8") as f:
        return {r["dish"]: r["video_id"].strip() for r in csv.DictReader(f) if r["video_id"]}


async def apply_pins(
    session: AsyncSession, yt: YouTube, pins: dict[str, str], *, report: SyncReport
) -> SyncReport:
    """레시피를 쓴 기준 영상으로 고정해요. 이미 그 영상이면 API를 안 불러요.

    볼 수 없는 영상(비공개·퍼가기 막힘)이면 고정하지 않고 평소처럼 자동으로 찾아요.
    """
    if not pins:
        return report
    dishes = (
        (
            await session.execute(
                select(Dish).where(
                    Dish.name_ko.in_({k.split("@")[0] for k in pins}), Dish.status == "reviewed"
                )
            )
        )
        .scalars()
        .all()
    )
    want: list[tuple[Dish, str]] = []
    for d in dishes:
        # 이름이 같은 메뉴가 여럿이면 '이름@출처'(김치찌개@mafra)로 따로 고정해요
        vid = pins.get(f"{d.name_ko}@{d.source}") or pins.get(d.name_ko)
        if not vid:
            continue
        row = await session.get(DishVideo, d.id)
        if row is None or not (
            row.source == "manual" and row.youtube_id == vid and row.status == "ok"
        ):
            want.append((d, vid))
    if not want:
        return report
    ids = sorted({v for _, v in want})
    infos: dict[str, VideoInfo] = {}
    try:
        for start in range(0, len(ids), 50):
            infos.update({v.id: v for v in await yt.details(ids[start : start + 50])})
    except QuotaExceeded:
        report.quota_hit = True
        return report
    except YouTubeError as e:
        log.warning("기준 영상 확인 실패: %s", e)
        return report
    for d, vid in want:
        info = infos.get(vid)
        if info is None or not info.embeddable or not info.public or info.live:
            log.warning("기준 영상을 볼 수 없어요: %s %s", d.name_ko, vid)
            continue
        await pin_video(session, d.id, info)
        report.pinned += 1
    await session.commit()
    return report


REMATCH_MARGIN = 0.3  # 이만큼 더 맞아야 바꿔요 (날마다 이리저리 바뀌지 않게)


async def rematch(
    session: AsyncSession, yt: YouTube, seed: dict[str, list[str]], *, report: SyncReport
) -> SyncReport:
    """이미 붙은 자동 영상을 설명란 재료로 다시 봐요. 후보 중 재료가 더 맞는 영상이 있으면 바꿔요.

    미리 찾은 후보(seed)만 봐서 검색을 안 써요 (50개에 1단위). 사람이 고른 영상은 그대로 둬요.
    """
    from app.videos.picker import MIN_MATCH
    from app.videos.recipe_match import recipe_match

    rows = (
        await session.execute(
            select(Dish, DishVideo)
            .join(DishVideo, DishVideo.dish_id == Dish.id)
            .where(
                Dish.status == "reviewed",
                Dish.name_ko.in_(list(seed)),
                DishVideo.source == "auto",
                DishVideo.status == "ok",
            )
        )
    ).all()
    if not rows:
        return report
    ids = sorted({i for d, r in rows for i in [*seed[d.name_ko], r.youtube_id] if i})
    infos: dict[str, VideoInfo] = {}
    try:
        for start in range(0, len(ids), 50):
            infos.update({v.id: v for v in await yt.details(ids[start : start + 50])})
    except QuotaExceeded:
        report.quota_hit = True
        return report
    except YouTubeError as e:
        log.warning("후보 영상 다시 보기 실패: %s", e)
        return report
    foods = await dish_foods(session, [d.id for d, _ in rows])
    with_steps = set(
        await session.scalars(
            select(RecipeStep.dish_id).where(RecipeStep.dish_id.in_([d.id for d, _ in rows]))
        )
    )
    for d, row in rows:
        rejected = set(row.rejected_ids or [])
        cands = [infos[i] for i in {*seed[d.name_ko], row.youtube_id} if i in infos]
        best = pick_video(
            row.search_key or video_key(d.name_ko),
            d.name_ko,
            cands,
            frozenset(rejected),
            foods[d.id],
        )
        cur_info = infos.get(row.youtube_id or "")
        cur = recipe_match(cur_info.description, foods[d.id]) if cur_info else None
        if best is None:
            # 맞는 후보가 없고 지금 영상도 재료가 다른 요리면 내려요. 순서 글이 있는 메뉴만
            # (앱이 영상 대신 글을 보여줘요). 순서 글이 없는 메뉴는 레시피를 고칠 때까지 둬요
            if cur is not None and cur < MIN_MATCH and d.id in with_steps:
                row.status = "reported"
                row.rejected_ids = sorted({*rejected, row.youtube_id})
                report.dropped += 1
            continue
        if best.id == row.youtube_id:
            continue
        new = recipe_match(best.description, foods[d.id])
        if new is None or (cur is not None and new < cur + REMATCH_MARGIN):
            continue
        row.youtube_id = best.id
        row.title = best.title[:300]
        row.channel = best.channel[:200]
        row.duration_s = best.duration_s
        row.view_count = best.view_count
        report.rematched += 1
    await session.commit()
    return report


async def apply_seed(
    session: AsyncSession,
    yt: YouTube,
    seed: dict[str, list[str]],
    *,
    now: datetime | None = None,
    report: SyncReport | None = None,
    retry_none: bool = False,
) -> SyncReport:
    """미리 찾아 둔 후보를 공식 API로 확인해서 붙여요 (검색 안 씀, 50개에 1단위).

    후보 중 공개·퍼가기 되는 첫 영상을 써요. 맞는 후보가 없으면 그 메뉴는 평소처럼 검색으로 찾아요.
    retry_none: 전에 찾았는데 영상이 없던 메뉴도 새 후보로 다시 봐요 (후보 파일이 바뀌었을 때).
    """
    now = now or datetime.now(UTC)
    report = report or SyncReport()
    want: list[tuple[Dish, DishVideo | None, set[str], list[str]]] = []
    for d in await dishes_to_search(session, now, include_none=retry_none):
        row, rejected = await _row(session, d.id)
        if row is not None and row.status == "none" and not retry_none:
            continue  # 후보를 이미 확인했는데 안 맞았어요
        ids = [i for i in seed.get(d.name_ko, []) if i not in rejected]
        if ids:
            want.append((d, row, rejected, ids))
    all_ids = sorted({i for *_, ids in want for i in ids})
    infos: dict[str, VideoInfo] = {}
    for start in range(0, len(all_ids), 50):
        try:
            infos.update({v.id: v for v in await yt.details(all_ids[start : start + 50])})
        except QuotaExceeded:
            report.quota_hit = True
            return report
        except YouTubeError as e:
            log.warning("후보 영상 확인 실패: %s", e)
            return report
    foods = await dish_foods(session, [d.id for d, *_ in want])
    for d, row, rejected, ids in want:
        key = video_key(d.name_ko)
        cands = [infos[i] for i in ids if i in infos]
        best = pick_video(key, d.name_ko, cands, frozenset(rejected), foods[d.id])
        if best is None:
            continue  # 후보가 안 맞으면 평소처럼 검색해요
        _save(session, d.id, row, key, rejected, best, None, now)
        report.seeded += 1
        report.found += 1
        report.picks.append((d.name_ko, key, best))
    await session.commit()
    return report


async def daily_sync(
    session: AsyncSession,
    yt: YouTube,
    *,
    daily_searches: int,
    now: datetime | None = None,
    new_seed: bool = False,
) -> SyncReport:
    """하루 몫: 점검 먼저(싸요), 오늘 남은 검색 수만큼 채우기.

    new_seed: 서버가 막 켜졌어요. 배포로 후보 파일이 바뀌었을 수 있어 영상이 없던 메뉴도 다시 봐요.
    """
    now = now or datetime.now(UTC)
    report = await recheck(session, yt, now=now)
    if report.quota_hit:
        return report
    await audit_existing(session, report)
    await apply_pins(session, yt, load_pins(), report=report)
    if report.quota_hit:
        return report
    await apply_seed(session, yt, load_seed(), now=now, report=report, retry_none=new_seed)
    if report.quota_hit:
        return report
    await rematch(session, yt, load_seed(), report=report)
    if report.quota_hit:
        return report
    left = max(0, daily_searches - await searches_today(session, now))
    # 남은 검색이 없어도 검색 없이 같이 쓸 수 있는 새 메뉴는 채워요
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
    new_seed = True
    while True:
        now = datetime.now(UTC)
        if resume_at is None or now >= resume_at:
            try:
                async with session_factory() as session:
                    report = await daily_sync(
                        session, yt, daily_searches=daily_searches, now=now, new_seed=new_seed
                    )
                if (
                    report.searched
                    or report.checked
                    or report.reused
                    or report.seeded
                    or report.dropped
                    or report.pinned
                    or report.rematched
                ):
                    log.warning("요리 영상: %s", report.line())
                if report.quota_hit:
                    resume_at = quota_day_start(now) + timedelta(days=1, minutes=5)
                else:
                    new_seed = False
            except Exception:  # noqa: BLE001 — 영상은 부가 기능이라 서버를 멈추지 않아요
                log.exception("요리 영상 채우기 실패")
        await asyncio.sleep(every_s)
