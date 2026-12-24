"""요리 영상 자동 채우기: 가짜 유튜브로 고르기·채우기·점검·신고를 확인해요 (실제 API 안 불러요)."""
# ruff: noqa: F811 — 픽스처(api, catalog)를 test_api에서 가져와 인자 이름으로 써요

import unicodedata
from datetime import UTC, datetime, timedelta
from uuid import uuid4

import httpx
import pytest
from sqlalchemy import update

from app.models import Dish, DishVideo, RecipeStep, VideoReport
from app.videos.keys import needs_video, required_words, video_key
from app.videos.picker import missing_food, pick_video, search_query, wrong_dish
from app.videos.sync import (
    SyncReport,
    apply_pins,
    apply_seed,
    audit_existing,
    daily_sync,
    fill_missing,
    pin_video,
    recheck,
    rematch,
    searches_today,
)
from app.videos.youtube import QuotaExceeded, VideoInfo, YouTubeApi, parse_duration
from tests.test_api import api, catalog  # noqa: F401 — 픽스처

NOW = datetime(2026, 12, 21, 12, 0, tzinfo=UTC)


def vid(id, title, *, dur=300, views=50_000, embeddable=True, public=True):
    return VideoInfo(id, title, "채널", dur, views, embeddable, public)


class FakeYouTube:
    """검색 열쇠(검색어에서 ' 레시피'를 뺀 것)로 영상 목록을 주는 가짜 유튜브."""

    def __init__(self, videos: dict[str, list[VideoInfo]], *, quota_after: int | None = None):
        self.videos = videos
        self.by_id = {v.id: v for vs in videos.values() for v in vs}
        self.searches: list[str] = []
        self.quota_after = quota_after

    async def search(self, query: str, max_results: int = 10) -> list[str]:
        if self.quota_after is not None and len(self.searches) >= self.quota_after:
            raise QuotaExceeded("할당량")
        key = query.removesuffix(" 레시피")
        self.searches.append(key)
        return [v.id for v in self.videos.get(key, [])][:max_results]

    async def details(self, ids: list[str]) -> list[VideoInfo]:
        return [self.by_id[i] for i in ids if i in self.by_id]


# ── 순수 함수 ───────────────────────────────────────────────────────


def test_parse_duration():
    assert parse_duration("PT4M13S") == 253
    assert parse_duration("PT1H2M") == 3720
    assert parse_duration("PT45S") == 45
    assert parse_duration("P0D") == 0
    assert parse_duration("") == 0


def test_video_key_per_dish():
    # 메뉴마다 따로 찾아요: 꾸밈말만 빼고, 제목에는 요리 이름이 있어야 해요
    assert video_key("유자삼치구이") == "유자삼치구이"
    assert required_words("유자삼치구이") == ["삼치구이"]
    assert video_key("저염 된장으로 맛을 낸 황태해장국") == "황태해장국"
    assert video_key("치커리샐러드와 올리브 마늘 소스") == "치커리샐러드"
    assert video_key("닭가슴살 고구마 도시락") == "닭가슴살 고구마"
    assert required_words("새우 샐러드") == ["새우", "샐러드"]
    assert required_words("포항초사과샐러드") == ["샐러드"]
    assert needs_video("고등어구이") and not needs_video("사과 한 개")
    assert not needs_video("견과류 한 줌") and not needs_video("딸기 한 접시")
    # 이름만으로는 요리인지 모르는 메뉴는 엉뚱한 영상(연못 꾸미기)이 붙어서 찾지 않아요
    assert not needs_video("봄날의 연못") and not needs_video("바나나")
    assert needs_video("바나나 땅콩버터")
    assert search_query("김치찌개") == "김치찌개 레시피"


def test_pick_video_filters_and_scores():
    videos = [
        vid("shorts", "김치찌개 #shorts", dur=40),
        vid("mukbang", "김치찌개 먹방 ASMR"),
        vid("noembed", "김치찌개 황금레시피", embeddable=False),
        vid("long", "김치찌개 레시피 1시간 모음", dur=3600),
        vid("fewviews", "김치찌개 레시피", views=10),
        vid("other", "된장찌개 끓이는 법", views=5_000_000),
        vid("ok1", "돼지고기 김치찌개 맛있게 끓이는 법", views=100_000),
        vid("ok2", "김치찌개", views=200_000),
    ]
    best = pick_video("김치찌개", "돼지고기 김치찌개", videos)
    assert best is not None and best.id == "ok1"
    # 신고된 영상은 다시 고르지 않아요
    assert pick_video("김치찌개", "돼지고기 김치찌개", videos, frozenset({"ok1"})).id == "ok2"
    assert pick_video("김치찌개", "돼지고기 김치찌개", videos[:6]) is None
    # 다른 표기도 맞아요 (계란 ↔ 달걀)
    assert pick_video("계란말이", "계란말이", [vid("e", "달걀말이 쉽게 만들기")]).id == "e"
    # 넓은 갈래는 재료도 제목에 있어야 해요
    assert pick_video("새우 샐러드", "새우 샐러드", [vid("s", "연어 샐러드 레시피")]) is None


async def test_youtube_api_sends_key_in_header_and_reads_quota_error(monkeypatch):
    seen = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen["key"] = request.headers.get("X-Goog-Api-Key")
        seen["url"] = str(request.url)
        if request.url.path.endswith("/search"):
            return httpx.Response(200, json={"items": [{"id": {"videoId": "abc"}}]})
        return httpx.Response(
            403, json={"error": {"errors": [{"reason": "quotaExceeded"}], "code": 403}}
        )

    real = httpx.AsyncClient

    def client(**kw):
        return real(transport=httpx.MockTransport(handler), **kw)

    monkeypatch.setattr(httpx, "AsyncClient", client)
    yt = YouTubeApi("test-key")
    assert await yt.search("김치찌개 레시피") == ["abc"]
    assert seen["key"] == "test-key" and "test-key" not in seen["url"]
    with pytest.raises(QuotaExceeded):
        await yt.details(["abc"])


# ── DB ─────────────────────────────────────────────────────────────


@pytest.fixture
async def dishes(db_session, catalog):
    """로컬 DB에 실제 메뉴가 있어도 테스트 메뉴만 보이게 해요 (테스트 끝에 되돌려져요)."""
    await db_session.execute(
        update(Dish)
        .where(Dish.status == "reviewed", Dish.id.not_in(catalog["dish_ids"]))
        .values(status="hidden")
    )
    return catalog


def _fake_for(catalog, **extra) -> FakeYouTube:
    """테스트 메뉴의 검색 열쇠마다 맞는 영상 하나씩."""
    keys = {video_key(n) for n in catalog["by_name"]}
    videos = {k: [vid(f"v{i}", f"{k} 레시피")] for i, k in enumerate(sorted(keys))}
    videos.update(extra)
    return FakeYouTube(videos)


async def _add_dish(db_session, like_id: int, name: str) -> int:
    """테스트 메뉴 하나를 이름만 바꿔 복사해요."""
    src = await db_session.get(Dish, like_id)
    cols = {c.key: getattr(src, c.key) for c in Dish.__table__.columns if c.key != "id"}
    d = Dish(**{**cols, "name_ko": name, "source_ref": f"video-test-{uuid4().hex}"})
    db_session.add(d)
    await db_session.flush()
    return d.id


async def test_fill_searches_each_dish_and_reuses_same_name(db_session, dishes):
    base = dishes["by_name"]["테스트 두부조림"]
    a = await _add_dish(db_session, base, "유자삼치구이")
    b = await _add_dish(db_session, base, "맛간장삼치구이")
    yt = _fake_for(
        dishes,
        유자삼치구이=[vid("yuja", "유자 삼치구이 만들기")],
        맛간장삼치구이=[vid("mat", "맛간장 삼치구이 레시피")],
    )
    report = await fill_missing(db_session, yt, limit=1000, now=NOW)
    # 비슷한 메뉴도 따로 찾아요
    assert {"유자삼치구이", "맛간장삼치구이"} <= set(yt.searches)
    assert (await db_session.get(DishVideo, a)).youtube_id == "yuja"
    assert (await db_session.get(DishVideo, b)).youtube_id == "mat"
    assert report.searched == len(yt.searches)
    assert await searches_today(db_session, NOW) == len(yt.searches)
    # 이름이 똑같은 메뉴만 검색 없이 같이 써요
    c = await _add_dish(db_session, base, "유자삼치구이")
    r = await fill_missing(db_session, yt, limit=0, now=NOW)
    assert r.searched == 0 and r.reused == 1
    assert (await db_session.get(DishVideo, c)).youtube_id == "yuja"
    # 하루 검색 수 안에서만 찾아요
    d = await _add_dish(db_session, base, "레몬삼치구이")
    assert (await fill_missing(db_session, yt, limit=0, now=NOW)).searched == 0
    assert await db_session.get(DishVideo, d) is None
    # 그냥 먹는 것은 찾지 않아요
    fruit = await _add_dish(db_session, base, "사과 한 개")
    await fill_missing(db_session, yt, limit=1000, now=NOW)
    assert await db_session.get(DishVideo, fruit) is None


async def test_none_retried_after_30_days_and_quota_stops(db_session, dishes):
    egg = dishes["by_name"]["테스트 계란말이"]
    yt = _fake_for(dishes, **{"테스트 계란말이": []})
    await fill_missing(db_session, yt, limit=1000, now=NOW)
    row = await db_session.get(DishVideo, egg)
    assert row.status == "none" and row.youtube_id is None
    soon = await fill_missing(db_session, yt, limit=1000, now=NOW + timedelta(days=29))
    assert soon.searched == 0
    later = await fill_missing(db_session, yt, limit=1000, now=NOW + timedelta(days=31))
    assert later.searched == 1

    # 할당량에 걸리면 멈추고 표시해요
    quota = FakeYouTube({}, quota_after=0)
    row.status = "gone"
    await db_session.commit()
    r = await fill_missing(db_session, quota, limit=10, now=NOW + timedelta(days=31))
    assert r.quota_hit and r.searched == 0


async def test_recheck_marks_gone_and_refills_with_other_video(db_session, dishes):
    egg = dishes["by_name"]["테스트 계란말이"]
    yt = _fake_for(dishes)
    await fill_missing(db_session, yt, limit=1000, now=NOW)
    first = (await db_session.get(DishVideo, egg)).youtube_id
    # 첫 영상이 비공개가 되고, 새 영상이 올라왔어요
    yt.by_id[first] = vid(first, "계란말이 레시피", public=False)
    yt.by_id["new"] = vid("new", "계란말이 만들기")
    yt.videos["테스트 계란말이"] = [yt.by_id[first], yt.by_id["new"]]
    week = NOW + timedelta(days=8)
    report = await daily_sync(db_session, yt, daily_searches=90, now=week)
    assert report.gone == 1 and report.searched == 1
    row = await db_session.get(DishVideo, egg)
    assert row.status == "ok" and row.youtube_id == "new" and first in row.rejected_ids
    # 하루 검색 수를 넘지 않아요
    assert (await daily_sync(db_session, yt, daily_searches=0, now=week)).searched == 0
    assert (await recheck(db_session, yt, now=week)).checked == 0  # 7일 안에는 다시 점검 안 해요


async def test_dish_detail_video_and_report(api, dishes, db_session):
    await api.login()
    egg = dishes["by_name"]["테스트 계란말이"]
    r = await api.c.get(f"/v1/dishes/{egg}")
    assert r.json()["video"] is None
    assert (await api.c.post(f"/v1/dishes/{egg}/video/report")).status_code == 404

    await fill_missing(db_session, _fake_for(dishes), limit=1000, now=NOW)
    video = (await api.c.get(f"/v1/dishes/{egg}")).json()["video"]
    assert video["title"] == "테스트 계란말이 레시피" and video["youtube_id"]

    # 신고하면 바로 내려가고, 다음 찾기에서 그 영상은 고르지 않아요
    r = await api.c.post(f"/v1/dishes/{egg}/video/report")
    assert r.status_code == 204
    assert (await api.c.get(f"/v1/dishes/{egg}")).json()["video"] is None
    row = await db_session.get(DishVideo, egg)
    assert row.status == "reported" and video["youtube_id"] in row.rejected_ids
    reports = await db_session.get(VideoReport, (egg, video["youtube_id"], row_user(api)))
    assert reports is not None
    yt = _fake_for(dishes)
    await fill_missing(db_session, yt, limit=1000, now=NOW)
    assert yt.searches == ["테스트 계란말이"]
    assert (await db_session.get(DishVideo, egg)).status == "none"


def row_user(api):
    import uuid

    from app.auth.tokens import read_access_token

    token = api.c.headers["Authorization"].removeprefix("Bearer ")
    return uuid.UUID(str(read_access_token(token)))


async def test_pinned_video_survives_report(api, dishes, db_session):
    await api.login()
    egg = dishes["by_name"]["테스트 계란말이"]
    await pin_video(db_session, egg, vid("mine", "계란말이 정석"))
    await db_session.commit()
    assert (await api.c.post(f"/v1/dishes/{egg}/video/report")).status_code == 204
    assert (await api.c.get(f"/v1/dishes/{egg}")).json()["video"]["youtube_id"] == "mine"
    yt = _fake_for(dishes)
    await fill_missing(db_session, yt, limit=1000, now=NOW)
    assert "테스트 계란말이" not in yt.searches


async def test_seed_candidates_checked_with_official_api(db_session, dishes):
    egg = dishes["by_name"]["테스트 계란말이"]
    tofu = dishes["by_name"]["테스트 두부조림"]
    yt = _fake_for(dishes)
    # 첫 후보는 퍼가기 막힘, 둘째 후보를 써요. 두부조림 후보는 모두 사라졌어요
    yt.by_id["blocked"] = vid("blocked", "계란말이", embeddable=False)
    yt.by_id["good"] = vid("good", "계란말이 쉽게")
    seed = {"테스트 계란말이": ["blocked", "good"], "테스트 두부조림": ["deleted"]}
    report = await apply_seed(db_session, yt, seed, now=NOW)
    assert report.seeded == 1 and yt.searches == []
    row = await db_session.get(DishVideo, egg)
    assert row.youtube_id == "good" and row.status == "ok"
    # 미리 찾은 후보는 하루 검색 수에 들어가지 않아요
    assert await searches_today(db_session, NOW) == 0
    # 후보가 안 맞은 메뉴는 평소처럼 검색해요
    await fill_missing(db_session, yt, limit=1000, now=NOW)
    assert "테스트 두부조림" in yt.searches and "테스트 계란말이" not in yt.searches
    assert (await db_session.get(DishVideo, tofu)).status == "ok"


async def test_new_seed_retries_dishes_without_video(db_session, dishes):
    """전에 찾았는데 영상이 없던 메뉴도, 서버가 새로 켜지면 새 후보로 다시 봐요."""
    egg = dishes["by_name"]["테스트 계란말이"]
    db_session.add(DishVideo(dish_id=egg, status="none", search_key="계란말이", searched_at=NOW))
    await db_session.commit()
    yt = _fake_for(dishes)
    yt.by_id["good"] = vid("good", "계란말이 쉽게")
    seed = {"테스트 계란말이": ["good"]}
    assert (await apply_seed(db_session, yt, seed, now=NOW)).seeded == 0
    assert (await apply_seed(db_session, yt, seed, now=NOW, retry_none=True)).seeded == 1
    row = await db_session.get(DishVideo, egg)
    assert row.youtube_id == "good" and row.status == "ok"


def test_missing_food_in_title_is_another_dish():
    """메뉴 이름에 든 재료가 제목에 없으면 다른 요리예요. 같은 재료의 다른 말은 괜찮아요."""
    assert missing_food("두부볶음 만드는 법", "두부 새우볶음") == "새우"
    assert missing_food("토마토 계란볶음", "당근 달걀볶음") == "당근"
    assert missing_food("4가지 맛 스틱 쿠키 만들기", "오이 스틱과 쌈장") == "오이"
    assert missing_food("부추 계란 볶음", "달걀 부추볶음") is None
    assert missing_food("돼지고기마늘쫑볶음", "돼지안심 마늘종볶음") is None
    # 양배추찜은 배추찜이 아니에요
    assert missing_food("양배추찜 레시피", "돼지고기 배추찜") == "돼지"
    assert missing_food("돼지고기 양배추찜", "돼지고기 배추찜") == "배추"
    # 찌개의 고기·두부는 제목에 안 적는 일이 많아요. 생선은 적어야 해요
    assert missing_food("김치찌개 황금레시피", "돼지고기 김치찌개") is None
    assert missing_food("김치찌개 황금레시피", "꽁치 김치찌개") == "꽁치"
    # 자모가 풀린 제목(NFD)도 읽어요
    assert missing_food(unicodedata.normalize("NFD", "연어 구이"), "연어 구이") is None


def test_wrong_dish_by_meat_and_plain_rice():
    seaweed = ("미역류_미역_전체_말린것", "참기름", "국간장")
    assert wrong_dish("미역국", "미역국", "[소고기 미역국] 끓이는 비법", seaweed)
    assert not wrong_dish("미역국", "미역국", "가장 맛있는 미역국 끓이는 법", seaweed)
    # 재료에 있으면 괜찮아요 (쇠고기 = 소고기)
    beef = (*seaweed, "쇠고기_양지")
    assert not wrong_dish("미역국", "미역국", "소고기미역국 1등 레시피", beef)
    assert not wrong_dish("소고기 미역국", "소고기 미역국", "소고기미역국 레시피", seaweed)
    # 맨밥은 밥 짓는 법만
    assert wrong_dish("흰쌀밥", "흰쌀밥", "'흰쌀밥' 드시지 마시고 한스푼 넣어보세요", ("쌀밥",))
    assert not wrong_dish("흰쌀밥", "흰쌀밥", "실패없이 흰쌀밥 짓는 법", ("쌀밥",))
    # 끝말(무침)만 같은 다른 요리는 빼요. 메뉴 이름이 그대로 있거나 주재료가 있으면 괜찮아요
    jjukkumi = ("문어류_주꾸미_생것", "돌나물_생것", "오이_생것")
    assert wrong_dish("주꾸미돌나물무침", "주꾸미돌나물무침", "인생반찬 콩나물 무침", jjukkumi)
    assert wrong_dish("주꾸미돌나물무침", "주꾸미돌나물무침", "돌나물무침 만들기", jjukkumi)
    title = "쭈꾸미 돌나물 무침 만들기"
    assert not wrong_dish("주꾸미돌나물무침", "주꾸미돌나물무침", title, jjukkumi)
    kimchi = ("배추김치", "쌀밥", "달걀")
    assert not wrong_dish("김치볶음밥", "김치볶음밥", "김치볶음밥 황금레시피", kimchi)
    # 돼지고기 메뉴에 돼지갈비찜 영상은 괜찮고, 소갈비찜 영상은 빼요
    pork = ("돼지고기", "무", "배")
    assert not wrong_dish("과일갈비찜", "과일갈비찜", "대박 돼지갈비찜", pork)
    assert wrong_dish("과일갈비찜", "과일갈비찜", "소갈비찜 레시피", pork)
    # 굴소스, 오리지널 같은 말은 해물·고기로 보지 않아요
    assert not wrong_dish("청경채볶음", "청경채볶음", "굴소스 청경채볶음 오리지널", ())


async def test_audit_drops_wrong_dish_video(db_session, dishes):
    egg = dishes["by_name"]["테스트 계란말이"]
    yt = _fake_for(
        dishes, **{"테스트 계란말이": [vid("ham", "햄 계란말이"), vid("bacon", "베이컨 계란말이")]}
    )
    await fill_missing(db_session, yt, limit=1000, now=NOW)
    row = await db_session.get(DishVideo, egg)
    assert row.youtube_id == "ham"  # 햄은 다른 뜻도 있어 거르지 않아요
    # 예전 기준으로 붙은 '베이컨 계란말이'는 다시 보면 내려요
    row.youtube_id, row.title = "bacon", "베이컨 계란말이"
    await db_session.commit()
    report = await audit_existing(db_session)
    assert report.dropped == 1
    row = await db_session.get(DishVideo, egg)
    assert row.status == "reported" and "bacon" in row.rejected_ids


def test_ingredient_lines_from_description():
    from app.videos.recipe_match import ingredient_lines

    desc = (
        "오늘은 궁보계정!\n[재료]\n닭다리살 300g\n- 땅콩 1줌\n간장 2큰술\n소금 약간\n"
        "구독 좋아요 1개 부탁\nhttps://x.y/1개"
    )
    assert ingredient_lines(desc) == ["닭다리살 300g", "땅콩 1줌", "간장 2큰술", "소금 약간"]


async def test_pin_recipe_source_video(db_session, dishes):
    egg = dishes["by_name"]["테스트 계란말이"]
    yt = FakeYouTube({"x": [vid("src", "아무 제목"), vid("priv", "비공개", public=False)]})
    report = await apply_pins(
        db_session, yt, {"테스트 계란말이": "src", "없는 메뉴": "src"}, report=SyncReport()
    )
    assert report.pinned == 1
    row = await db_session.get(DishVideo, egg)
    assert row.source == "manual" and row.youtube_id == "src"
    # 이미 고정돼 있으면 다시 고치지 않고, 볼 수 없는 영상은 고정하지 않아요
    again = await apply_pins(db_session, yt, {"테스트 계란말이": "src"}, report=SyncReport())
    assert again.pinned == 0
    bad = await apply_pins(db_session, yt, {"테스트 계란말이": "priv"}, report=SyncReport())
    assert bad.pinned == 0
    assert (await db_session.get(DishVideo, egg)).youtube_id == "src"
    # 이름이 같은 메뉴는 '이름@출처'로 따로 고정해요 (출처가 다르면 건드리지 않아요)
    yt2 = FakeYouTube({"x": [vid("src2", "다른 영상")]})
    source = (await db_session.get(Dish, egg)).source
    other = await apply_pins(
        db_session, yt2, {"테스트 계란말이@다른출처": "src2"}, report=SyncReport()
    )
    assert other.pinned == 0
    mine = await apply_pins(
        db_session, yt2, {f"테스트 계란말이@{source}": "src2"}, report=SyncReport()
    )
    assert mine.pinned == 1


def test_recipe_match_by_description():
    from app.videos.recipe_match import recipe_match

    foods = ("돼지고기_앞다리_생것", "배추김치", "두부")
    good = "[재료]\n삼겹살 200g\n김치 1/4포기\n두부 반 모"
    beef = "소고기 200g\n배추김치 300g\n두부 1모"
    assert recipe_match(good, foods) == 1.0  # 삼겹살은 돼지고기와 같은 묶음
    assert recipe_match(beef, foods) == 2 / 3 - 0.5 - 0.5 * 0  # 돼지고기 빠짐, 소고기 더함
    assert recipe_match("맛있게 만들어 봐요", foods) is None  # 재료 목록 없음
    # 같은 재료의 다른 이름(계란·쭈꾸미), 묶음 이름 뒤의 재료(문어류_주꾸미)
    squid = ("문어류_주꾸미_육_생것_군산_평균", "달걀_생것", "양파_생것")
    assert recipe_match("쭈꾸미 500g\n계란 2개\n양파 1개", squid) == 1.0
    # 참치액·새우젓 같은 양념은 해물로 세지 않아요
    stew = ("동태_육_얼린것_대표_평균", "무_조선무_뿌리_생것", "새우류_젓새우_전체_젓갈_대표_평균")
    assert recipe_match("동태 1마리\n무 200g\n참치액 2큰술\n새우젓 1큰술", stew) == 1.0


async def test_rematch_moves_to_video_with_matching_ingredients(db_session, dishes):
    egg = dishes["by_name"]["테스트 계란말이"]
    db_session.add(
        DishVideo(
            dish_id=egg,
            source="auto",
            status="ok",
            youtube_id="cur",
            title="계란말이 레시피",
            search_key="계란말이",
            rejected_ids=[],
        )
    )
    await db_session.commit()
    cur = vid("cur", "계란말이 레시피")
    other = vid("new", "계란말이 만들기")
    cur = VideoInfo(**{**cur.__dict__, "description": "베이컨 3장\n대파 1대"})
    other = VideoInfo(**{**other.__dict__, "description": "테스트달걀 4개\n대파 약간"})
    yt = FakeYouTube({"x": [cur, other]})
    seed = {"테스트 계란말이": ["new"]}
    report = await rematch(db_session, yt, seed, report=SyncReport())
    assert report.rematched == 1
    assert (await db_session.get(DishVideo, egg)).youtube_id == "new"
    # 한 번 바꾼 뒤엔 그대로예요
    again = await rematch(db_session, yt, seed, report=SyncReport())
    assert again.rematched == 0


async def test_rematch_drops_wrong_recipe_video_when_steps_exist(db_session, dishes):
    egg = dishes["by_name"]["테스트 계란말이"]
    db_session.add(
        DishVideo(
            dish_id=egg,
            source="auto",
            status="ok",
            youtube_id="cur",
            title="계란말이 레시피",
            search_key="계란말이",
            rejected_ids=[],
        )
    )
    await db_session.commit()
    beef = VideoInfo(
        **{**vid("cur", "계란말이 레시피").__dict__, "description": "소고기 200g\n대파 1대"}
    )
    yt = FakeYouTube({"x": [beef]})
    # 순서 글이 없으면 레시피를 고칠 때까지 그대로 둬요
    report = await rematch(db_session, yt, {"테스트 계란말이": ["cur"]}, report=SyncReport())
    assert report.dropped == 0
    db_session.add(RecipeStep(dish_id=egg, step_no=1, text="달걀을 풀어\n부친다."))
    await db_session.commit()
    report = await rematch(db_session, yt, {"테스트 계란말이": ["cur"]}, report=SyncReport())
    assert report.dropped == 1
    row = await db_session.get(DishVideo, egg)
    assert row.status == "reported" and "cur" in row.rejected_ids


def test_other_dish_word_means_wrong_video():
    """삶은 닭가슴살에 닭가슴살 덮밥 영상은 붙이지 않아요."""
    from app.videos.picker import wrong_dish

    title = "[다이어트레시피/퀸요리]5분만에 만드는 초간단 닭가슴살 덮밥"
    assert wrong_dish("닭가슴살", "삶은 닭가슴살", title, ("닭고기",))
    assert not wrong_dish("닭가슴살 덮밥", "닭가슴살 덮밥", title, ("닭고기",))
