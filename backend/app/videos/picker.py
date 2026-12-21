"""검색 결과에서 메뉴에 맞는 요리 영상 하나 고르기 (DB 없는 순수 함수).

거르는 것: 퍼가기 막힘, 비공개, 생방송, 1분 미만(쇼츠)·15분 넘는 영상, 먹방·리뷰·광고,
조회수 1,000 미만, 제목에 검색 열쇠의 요리 이름(keys.required_words)이 없는 영상,
신고됐거나 사라진 영상.
메뉴 재료에 없는 고기·해물이 제목에 있는 영상(미역국 ← 소고기 미역국),
맨밥인데 밥 짓는 법이 아닌 영상도 빼요.
점수: 메뉴 이름 낱말이 제목에 많을수록 > '레시피·만드는 법' > 조회수 > 3~10분 길이.
"""

import math
import re

from app.videos.keys import key_variants, required_words
from app.videos.youtube import VideoInfo

MIN_SECONDS = 60
MAX_SECONDS = 15 * 60
MIN_VIEWS = 1000
BAD_WORDS = ("먹방", "asmr", "리뷰", "광고", "shorts", "쇼츠", "mukbang", "브이로그", "vlog")
RECIPE_WORDS = ("레시피", "만들기", "만드는", "끓이는", "요리법", "황금")

_PAREN = re.compile(r"\(.*?\)|\[.*?\]")

# 제목에 이 재료가 있는데 메뉴 이름·재료에 없으면 다른 요리 영상이에요 (미역국 ← 소고기 미역국).
# 다른 뜻으로도 쓰이는 말(굴소스, 오리지널, 햄버거, 멸치육수)은 넣지 않아요.
PROTEIN_GROUPS: tuple[tuple[str, ...], ...] = (
    ("소고기", "쇠고기", "한우", "차돌", "우삼겹", "불고기"),
    ("돼지", "삼겹", "목살", "앞다리", "제육", "수육"),
    ("닭",),
    ("오리고기", "훈제오리", "오리주물럭"),
    ("참치",), ("연어",), ("고등어",), ("꽁치",), ("삼치",), ("갈치",), ("새우",),
    ("오징어",), ("낙지",), ("주꾸미", "쭈꾸미"), ("문어",), ("홍합",), ("바지락",),
    ("조개",), ("전복",), ("황태", "북어", "코다리", "동태"), ("꽃게",), ("어묵",),
    ("스팸",), ("소시지", "소세지"), ("베이컨",),
)  # fmt: skip
# 맨밥(흰쌀밥, 현미밥…)은 밥 짓는 법 영상만 골라요
PLAIN_RICE = frozenset(
    ("흰밥", "흰쌀밥", "쌀밥", "백미밥", "현미밥", "잡곡밥", "보리밥", "흑미밥", "귀리밥", "찹쌀밥",
     "콩밥", "기장밥", "수수밥")
)  # fmt: skip


def _squash(text: str) -> str:
    return re.sub(r"\s+", "", text).lower()


def search_query(key: str) -> str:
    """검색어: 검색 열쇠(keys.video_key)에 '레시피'를 붙여요. 예: '김치찌개 레시피'."""
    return f"{key} 레시피"


def _has(title: str, word: str) -> bool:
    return any(_squash(v) in title for v in key_variants(word))


def other_protein(title: str, dish_name: str, foods: tuple[str, ...]) -> str | None:
    """제목에 있는데 메뉴 이름·재료에 없는 고기·해물 (없으면 None)."""
    title = _squash(title)
    mine = _squash(dish_name + " " + " ".join(foods))
    for group in PROTEIN_GROUPS:
        hit = next((w for w in group if w in title), None)
        if hit and not any(w in mine for w in group):
            return hit
    return None


def wrong_dish(key: str, dish_name: str, title: str, foods: tuple[str, ...]) -> bool:
    """제목으로 보아 다른 요리 영상인지 (재료에 없는 고기·해물, 맨밥인데 밥 짓기가 아님)."""
    if other_protein(title, dish_name, foods):
        return True
    return _squash(key) in PLAIN_RICE and "짓" not in _squash(title)


def score(
    key: str,
    dish_name: str,
    v: VideoInfo,
    rejected: frozenset[str] = frozenset(),
    foods: tuple[str, ...] = (),
) -> float | None:
    """영상 점수. 쓸 수 없는 영상이면 None. foods는 메뉴 재료 이름 (고기·해물 확인용)."""
    if v.id in rejected or not v.embeddable or not v.public or v.live:
        return None
    if not MIN_SECONDS <= v.duration_s <= MAX_SECONDS or v.view_count < MIN_VIEWS:
        return None
    title = _squash(v.title)
    if any(w in title for w in BAD_WORDS):
        return None
    if not all(_has(title, w) for w in required_words(key)):
        return None
    if wrong_dish(key, dish_name, v.title, foods):
        return None
    s = 0.0
    if _has(title, key.replace(" ", "")):
        s += 2
    words = _PAREN.sub(" ", dish_name).split()
    if _has(title, "".join(words)):
        s += 2
    s += sum(1 for w in words if _has(title, w))
    if any(w in title for w in RECIPE_WORDS):
        s += 1
    s += 0.5 * math.log10(v.view_count + 1)
    if 180 <= v.duration_s <= 600:
        s += 0.5
    return s


def pick_video(
    key: str,
    dish_name: str,
    videos: list[VideoInfo],
    rejected: frozenset[str] = frozenset(),
    foods: tuple[str, ...] = (),
) -> VideoInfo | None:
    best: tuple[float, VideoInfo] | None = None
    for v in videos:
        s = score(key, dish_name, v, rejected, foods)
        if s is not None and (best is None or s > best[0]):
            best = (s, v)
    return best[1] if best else None
