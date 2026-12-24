"""검색 결과에서 메뉴에 맞는 요리 영상 하나 고르기 (DB 없는 순수 함수).

거르는 것: 퍼가기 막힘, 비공개, 생방송, 1분 미만(쇼츠)·15분 넘는 영상, 먹방·리뷰·광고,
조회수 1,000 미만, 제목에 검색 열쇠의 요리 이름(keys.required_words)이 없는 영상,
신고됐거나 사라진 영상.
메뉴 재료에 없는 고기·해물이 제목에 있는 영상(미역국 ← 소고기 미역국),
메뉴 이름 낱말도 주재료도 제목에 없는 영상(주꾸미돌나물무침 ← 콩나물무침),
맨밥인데 밥 짓는 법이 아닌 영상도 빼요.
점수: 메뉴 이름 낱말이 제목에 많을수록 > '레시피·만드는 법' > 조회수 > 3~10분 길이.
"""

import math
import re
import unicodedata

from app.videos.keys import CATEGORY, key_variants, required_words
from app.videos.youtube import VideoInfo

MIN_SECONDS = 60
MAX_SECONDS = 15 * 60
MIN_VIEWS = 1000
# 강아지·사료: 사람이 먹는 요리가 아니에요 (강아지 화식, 강아지 케이크)
BAD_WORDS = (
    "먹방", "asmr", "리뷰", "광고", "shorts", "쇼츠", "mukbang", "브이로그", "vlog",
    "강아지", "사료",
)  # fmt: skip
RECIPE_WORDS = ("레시피", "만들기", "만드는", "끓이는", "요리법", "황금")

_PAREN = re.compile(r"\(.*?\)|\[.*?\]")

# 제목에 이 재료가 있는데 메뉴 이름·재료에 없으면 다른 요리 영상이에요 (미역국 ← 소고기 미역국).
# 다른 뜻으로도 쓰이는 말(굴소스, 오리지널, 햄버거, 멸치육수)은 넣지 않아요.
PROTEIN_GROUPS: tuple[tuple[str, ...], ...] = (
    ("소고기", "쇠고기", "한우", "차돌", "우삼겹", "불고기", "소갈비", "la갈비"),
    ("돼지", "삼겹", "목살", "앞다리", "제육", "수육"),
    ("닭",),
    ("오리고기", "훈제오리", "오리주물럭"),
    ("참치",), ("연어",), ("고등어",), ("꽁치",), ("삼치",), ("갈치",), ("새우",),
    ("오징어",), ("낙지",), ("주꾸미", "쭈꾸미"), ("문어",), ("홍합",), ("바지락",),
    ("조개",), ("전복",), ("황태", "북어", "코다리", "동태", "명태"), ("꽃게",), ("어묵",),
    ("스팸",), ("소시지", "소세지"), ("베이컨",),
)  # fmt: skip
# 맨밥(흰쌀밥, 현미밥…)은 밥 짓는 법 영상만 골라요
PLAIN_RICE = frozenset(
    ("흰밥", "흰쌀밥", "쌀밥", "백미밥", "현미밥", "잡곡밥", "보리밥", "흑미밥", "귀리밥", "찹쌀밥",
     "콩밥", "기장밥", "수수밥")
)  # fmt: skip


# 주재료로 치지 않는 흔한 재료 (밥·면·양념 채소). 이것만 맞아서는 같은 요리라고 보지 않아요.
GENERIC_FOODS = frozenset(
    ("쌀밥", "쌀", "국수", "양파", "마늘", "대파", "고추", "참깨", "들깨", "생강", "전분", "밀가루",
     "식용유", "올리브유", "버터", "설탕", "소금", "간장", "된장", "고추장", "다시마", "멸치")
)  # fmt: skip


def _squash(text: str) -> str:
    # 어떤 제목은 자모가 풀린 글자(NFD)로 와서, 합쳐야 낱말이 맞아요
    return re.sub(r"\s+", "", unicodedata.normalize("NFC", text)).lower()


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


# 메뉴 이름에 이 재료가 있으면 영상 제목에도 있어야 해요 (두부 새우볶음 ← 두부볶음은 다른 요리).
# 같은 재료를 부르는 다른 말은 한 묶음이에요. 긴 말이 먼저 맞아요 (양배추 > 배추).
# 양념(간장·된장·고추장·마늘·버터 등)은 제목에 잘 안 적어서 넣지 않아요.
NAME_FOODS: tuple[tuple[str, ...], ...] = (
    ("소고기", "쇠고기", "한우", "차돌", "우삼겹", "채끝", "부채살", "비프", "소불고기"),
    ("돼지", "삼겹", "목살", "앞다리", "제육", "수육", "돈"), ("닭", "치킨"),
    ("오징어", "진미채"), ("새우", "대하"),
    *(g for g in PROTEIN_GROUPS[3:] if g not in (("오징어",), ("새우",))),
    ("가자미",), ("대구",), ("임연수",), ("동태",), ("멸치",), ("맛살", "크래미"), ("햄",),
    ("달걀", "계란", "에그", "스크램블"), ("메추리알",), ("순두부", "연두부"), ("두부",), ("유부",),
    ("김치",), ("고구마",), ("감자",), ("단호박",), ("애호박", "호박"), ("당근",), ("양파",),
    ("대파", "파볶음", "파기름"), ("쪽파",), ("부추",), ("시금치",), ("콩나물",), ("숙주",),
    ("깻잎",), ("상추",), ("양상추",), ("양배추",), ("배추",), ("청경채",), ("브로콜리",),
    ("파프리카", "피망"), ("오이",), ("토마토",),
    ("버섯", "양송이", "새송이", "팽이", "표고", "느타리"),
    ("마늘종", "마늘쫑"), ("꽈리고추", "꽈리"), ("고사리",), ("도라지",), ("연근",), ("우엉",),
    ("미역",), ("다시마",), ("가지",), ("미나리",), ("쑥갓",), ("냉이",), ("달래",), ("아욱",),
    ("근대",), ("얼갈이",), ("봄동",), ("시래기", "우거지"), ("열무",), ("아스파라거스",),
    ("셀러리", "샐러리"), ("케일",), ("곤약",), ("바나나",), ("사과",), ("딸기",), ("블루베리",),
    ("아보카도",), ("옥수수", "콘"), ("오트밀", "귀리"), ("요거트", "요구르트"), ("치즈",),
    ("병아리콩",), ("들깨",), ("카레", "커리"), ("크림",), ("짜장", "춘장"), ("유자",), ("레몬",),
    ("바질",), ("우동",), ("당면",),
)  # fmt: skip


def _food_groups(name: str) -> list[tuple[str, ...]]:
    """메뉴 이름에 든 재료 묶음들. 긴 말부터 지워 가며 찾아요 (양배추를 배추로 세지 않게)."""
    rest = _squash(name)
    out = []
    pairs = sorted(((w, g) for g in NAME_FOODS for w in g), key=lambda t: -len(t[0]))
    for word, group in pairs:
        if word in rest:
            rest = rest.replace(word, " ")
            if group not in out:
                out.append(group)
    return out


# 찌개는 보통 소·돼지고기나 채소를 넣어 끓여서, 제목에 '김치찌개'만 있어도 돼지고기 김치찌개로 봐요
_STEW_OPTIONAL = ("소고기", "돼지", "두부", "애호박", "버섯", "쑥갓", "감자")


def missing_food(title: str, dish_name: str) -> str | None:
    """메뉴 이름에 든 재료 중 제목에 없는 것 (다 있으면 None).

    모든 메뉴에 만드는 순서가 있어서, 재료가 다른 영상을 붙이기보다 영상 없이 두는 쪽이 나아요
    (2026-12-25).
    """
    in_title = _food_groups(title)
    stew = _squash(dish_name).endswith("찌개") and "찌개" in _squash(title)
    for group in _food_groups(dish_name):
        if stew and group[0] in _STEW_OPTIONAL:
            continue
        if not any(set(group) & set(g) for g in in_title):
            return group[0]
    return None


def food_word(name: str) -> str:
    """재료 이름(식약처 '오징어류_오징어_생것')을 제목에서 찾을 낱말로: '오징어'."""
    word = _PAREN.sub("", name.split("_")[0]).strip()
    return word[:-1] if word.endswith("류") and len(word) > 2 else word


def main_words(key: str, dish_name: str, foods: tuple[str, ...]) -> set[str]:
    """영상 제목에 하나는 있어야 하는 말: 메뉴 이름 낱말과 많이 든 재료 두 가지 (두 글자 이상).

    끝말(무침·조림)만 같은 다른 요리(주꾸미돌나물무침 ← 콩나물무침)를 거르려고 써요.
    """
    words = {w for w in _PAREN.sub(" ", dish_name).split() if len(w) >= 2}
    words.add(key.replace(" ", ""))
    tops = [w for w in (food_word(f) for f in foods) if len(w) >= 2 and w not in GENERIC_FOODS]
    words |= set(tops[:2])
    return words - set(required_words(key)) - GENERIC_FOODS


# 제목에 이 말이 있는데 메뉴 이름에 없으면 다른 요리예요 (삶은 닭가슴살 ↔ 닭가슴살 덮밥).
OTHER_DISH_WORDS = (
    "덮밥",
    "볶음밥",
    "비빔밥",
    "김밥",
    "주먹밥",
    "샌드위치",
    "토스트",
    "파스타",
    "국수",
    "라면",
    "카레",
    "샐러드",
    "또띠아",
    "부리또",
)


# 메뉴 이름에 이 말이 있으면 같은 갈래로 쳐요 (가츠동 = 돈까스덮밥, 메밀소바 = 국수).
_SAME_KIND = {
    "덮밥": ("동", "덮밥"),
    "국수": ("면", "소바", "우동", "국수", "냉면"),
    "라면": ("면", "라면"),
    "샌드위치": ("토스트", "랩", "또띠아", "샌드위치", "버거"),
    "토스트": ("토스트", "샌드위치"),
    "또띠아": ("랩", "또띠아", "부리또", "퀘사디아"),
    "부리또": ("랩", "또띠아", "부리또"),
    "샐러드": ("샐러드", "포케"),
}


def other_dish_word(title: str, dish_name: str) -> str | None:
    """제목에 있는 한 그릇 요리 이름 중 메뉴 이름에 없는 것."""
    squashed, name = _squash(title), _squash(dish_name)
    for w in OTHER_DISH_WORDS:
        if w in squashed and not any(k in name for k in _SAME_KIND.get(w, (w,))):
            return w
    return None


def wrong_dish(key: str, dish_name: str, title: str, foods: tuple[str, ...]) -> bool:
    """제목으로 보아 다른 요리 영상인지.

    재료에 없는 고기·해물이 있거나, 메뉴 이름에 없는 한 그릇 요리(덮밥·샐러드 등)가 있거나,
    메뉴 이름에 든 재료가 제목에 없거나(두부 새우볶음 ← 두부볶음),
    메뉴 이름·주재료가 하나도 없거나(끝말만 같음), 맨밥인데 밥 짓기가 아니면 다른 요리예요.
    """
    if other_protein(title, dish_name, foods):
        return True
    if other_dish_word(title, dish_name):
        return True
    if missing_food(title, dish_name):
        return True
    if _squash(key) in PLAIN_RICE:
        return "짓" not in _squash(title)
    squashed = _squash(title)
    if _has(squashed, key.replace(" ", "")) or _has(squashed, _squash(dish_name)):
        return False  # 메뉴 이름이 그대로 있으면 같은 요리예요
    need = required_words(key)
    if len(need) >= 2 or need[-1] not in CATEGORY:
        # 꼭 있어야 하는 말이 여럿(등심·스테이크)이거나 요리 이름(계란말이·김치찌개)이면
        # 이미 충분히 맞아요. 넓은 갈래(무침·조림)만 있을 때 주재료를 더 봐요.
        return False
    words = main_words(key, dish_name, foods)
    if not words:
        return False
    return not any(_has(squashed, w) or _same_protein(squashed, w) for w in words)


def _same_protein(title: str, word: str) -> bool:
    """재료가 고기·해물이면 같은 무리의 다른 말도 쳐요 (돼지고기 ↔ 돼지갈비찜)."""
    for group in PROTEIN_GROUPS:
        if any(w in word for w in group):
            return any(w in title for w in group)
    return False


MIN_MATCH = 0.2  # 설명란 재료가 이보다 안 맞으면 쓰지 않아요
MATCH_WEIGHT = 4.0  # 설명란 재료가 다 맞으면 +4, 우리 레시피에 없는 고기가 있으면 묶음마다 -2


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
    # 제목에 메뉴의 주재료가 많이 보일수록 우리 레시피와 가까워요
    tops = [w for w in (food_word(f) for f in foods) if len(w) >= 2 and w not in GENERIC_FOODS]
    s += sum(1 for w in tops[:3] if _has(title, w))
    s += 0.5 * math.log10(v.view_count + 1)
    if 180 <= v.duration_s <= 600:
        s += 0.5
    # 설명란 재료가 우리 레시피와 맞을수록 앞에 둬요 (제목만 같은 다른 레시피를 피해요)
    if v.description:
        from app.videos.recipe_match import recipe_match

        m = recipe_match(v.description, foods)
        if m is not None:
            if m < MIN_MATCH:
                return (
                    None  # 설명란 재료가 거의 다른 요리예요 (영상이 없으면 앱은 순서 글을 보여줘요)
                )
            s += MATCH_WEIGHT * m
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
