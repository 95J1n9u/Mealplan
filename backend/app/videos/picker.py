"""검색 결과에서 메뉴에 맞는 요리 영상 하나 고르기 (DB 없는 순수 함수).

거르는 것: 퍼가기 막힘, 비공개, 생방송, 1분 미만(쇼츠)·15분 넘는 영상, 먹방·리뷰·광고,
조회수 1,000 미만, 제목에 메뉴의 핵심 낱말(이름 마지막 낱말, 예: 김치찌개)이 없는 영상,
신고됐거나 사라진 영상.
점수: 메뉴 이름이 통째로 제목에 있음 > 이름의 다른 낱말 > '레시피·만드는 법' > 조회수 > 3~10분 길이.
"""

import math
import re

from app.videos.youtube import VideoInfo

MIN_SECONDS = 60
MAX_SECONDS = 15 * 60
MIN_VIEWS = 1000
BAD_WORDS = ("먹방", "asmr", "리뷰", "광고", "shorts", "쇼츠", "mukbang", "브이로그", "vlog")
RECIPE_WORDS = ("레시피", "만들기", "만드는", "끓이는", "요리법", "황금")

_PAREN = re.compile(r"\(.*?\)|\[.*?\]")


def _squash(text: str) -> str:
    return re.sub(r"\s+", "", text).lower()


def search_query(dish_name: str) -> str:
    """검색어: 괄호 설명을 빼고 '레시피'를 붙여요. 예: '김치찌개 레시피'."""
    name = _PAREN.sub(" ", dish_name).strip()
    return f"{name} 레시피"


def score(dish_name: str, v: VideoInfo, rejected: frozenset[str] = frozenset()) -> float | None:
    """영상 점수. 쓸 수 없는 영상이면 None."""
    if v.id in rejected or not v.embeddable or not v.public or v.live:
        return None
    if not MIN_SECONDS <= v.duration_s <= MAX_SECONDS or v.view_count < MIN_VIEWS:
        return None
    title = _squash(v.title)
    if any(w in title for w in BAD_WORDS):
        return None
    words = [w for w in _PAREN.sub(" ", dish_name).split() if w]
    if not words or _squash(words[-1]) not in title:
        return None
    s = 0.0
    if _squash("".join(words)) in title:
        s += 3
    s += sum(1 for w in words[:-1] if _squash(w) in title)
    if any(w in title for w in RECIPE_WORDS):
        s += 1
    s += 0.5 * math.log10(v.view_count + 1)
    if 180 <= v.duration_s <= 600:
        s += 0.5
    return s


def pick_video(
    dish_name: str, videos: list[VideoInfo], rejected: frozenset[str] = frozenset()
) -> VideoInfo | None:
    best: tuple[float, VideoInfo] | None = None
    for v in videos:
        s = score(dish_name, v, rejected)
        if s is not None and (best is None or s > best[0]):
            best = (s, v)
    return best[1] if best else None
