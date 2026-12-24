"""만들기 난이도 판정: 쉬움(1) · 보통(2) · 어려움(3).

"쉬운 요리 위주" 식단에서 어려운 메뉴는 빼고, 쉬운 메뉴를 보통 메뉴보다 훨씬 자주 골라요.

- 어려움: 튀기기, 오븐·베이킹, 반죽·발효, 말기·속 채우기, 김치·장아찌 담그기, 오래 끓이기처럼
  손이 많이 가는 조리법이 메뉴 이름이나 조리 순서에 있으면 어려움이에요.
  조리 시간이 길거나(50분 이상) 살 재료가 많아도(12가지 이상) 어려움이에요.
- 쉬움: 위에 걸리지 않고, 살 재료 6가지 이하, 조리 시간 30분 이하(모르면 괜찮다고 봐요),
  조리 순서 글이 짧고, 오븐·찜통·재워 두기·부치기(전)·꼬치 같은 한 단계 더 가는 조리가
  없는 메뉴예요.
- 나머지는 보통이에요.

메뉴 이름과 조리 순서로 넓게 거르고, 사람이 검수 시트 tags로 바로잡을 수 있어요.
"""

import re
from collections.abc import Iterable

EASY = 1
NORMAL = 2
HARD = 3

# 검수 시트의 tags에 넣으면 자동 판정보다 우선해요.
TAG_EASY = "쉬운요리"
TAG_HARD = "어려운요리"

# 메뉴 이름에 들어 있으면 어려움
HARD_NAME_WORDS = (
    # 튀김
    "튀김",
    "강정",
    "탕수",
    "깐풍",
    "까스",
    "돈가스",
    "커틀릿",
    "크로켓",
    "빠스",
    "꿔바로우",
    # 반죽·빚기·베이킹
    "만두",
    "전병",
    "수제비",
    "옹심이",
    "라비올리",
    "타르트",
    "파이",
    "케이크",
    "머핀",
    "쿠키",
    "푸딩",
    "무스",
    "호떡",
    "웰링턴",
    # 다져 빚기
    "떡갈비",
    "함박",
    "완자",
    "동그랑땡",
    # 말기·속 채우기
    "롤",
    "김밥",
    "초밥",
    "순대",
    "소박이",
    "속채운",
    # 담그기
    "물김치",
    "백김치",
    "나박김치",
    "깍두기",
    "동치미",
    "섞박지",
    "장아찌",
    "피클",
    "정과",
    # 오래 끓이기
    "사골",
    "육개장",
)
# "말이"는 어려운 쪽이지만 달걀말이는 흔한 반찬이라 보통으로 봐요.
ROLL_WORD = "말이"
ROLL_EXCEPTIONS = ("달걀말이", "계란말이")
# 이름이 "김치"로 끝나면 김치를 담그는 메뉴예요 (두부김치처럼 볶은 김치를 곁들이는 건 빼요).
KIMCHI_ENDING = "김치"
KIMCHI_EXCEPTIONS = ("두부김치",)

# 조리 순서에 들어 있으면 어려움
HARD_STEP_WORDS = (
    "튀겨",
    "튀긴다",
    "튀기",
    "반죽",
    "발효",
    "하룻밤",
    "휘핑",
    "머랭",
    "돌돌",
    "빚어",
    "빚는",
    "밀대",
    "속을 채",
    "꼬치에 꿰",
)
# 메뉴 이름이나 조리 순서에 들어 있으면 쉬움은 아니에요 (보통 이상).
# 오븐은 없는 집이 많고, 찜통·체에 거르기·재워 두기는 한 단계 더 손이 가요.
EFFORT_WORDS = ("오븐", "예열", "찜통", "체에 내", "체에 걸", "숙성", "재워", "재운")
# 메뉴 이름에 들어 있으면 쉬움은 아니에요 (보통): 부치기, 꼬치에 꿰기, 겹겹이 쌓기, 당면 따로 볶기,
# 칠리소스 만들기처럼 한 단계 더 가요.
NOT_EASY_NAME_WORDS = (
    "부침",
    "꼬치",
    "밀푀유",
    "잡채",
    "칠리",
    # 손질이 번거로운 해물 (낙지·오징어·주꾸미는 내장·빨판 손질), 통생선 굽기 (가자미·갈치·조기)
    "낙지",
    "오징어",
    "주꾸미",
    "쭈꾸미",
    "문어",
    "가자미",
    "갈치",
    "조기",
    "도미",
    # 재료를 여러 가지 따로 손질하는 중국 요리, 오래 졸이는 우엉
    "팔보채",
    "경장육슬",
    "유산슬",
    "우엉",
)
# 이름이 이걸로 끝나면 부쳐 먹는 전이에요 (생선전, 호박전, 김치적).
NOT_EASY_ENDINGS = ("전", "적")
# 조리 순서에 "2시간", "1시간 30분"처럼 한 시간 이상 걸리는 말이 있으면 어려움
LONG_TIME = re.compile(r"(\d+)\s*시간")
# 콩·쌀을 불리거나 핏물을 빼느라 담가 두는 시간은 손이 안 가서 난이도에 안 세요
SOAKING = re.compile(r"(?:\d+\s*시간|하룻밤|반나절)[^.,/]{0,8}(?:불[리려린]|담[가그])")

HARD_PREP_MINUTES = 50
EASY_PREP_MINUTES = 30
HARD_BUY_COUNT = 12
EASY_BUY_COUNT = 6
# 조리 순서 글자 수 (식약처 레시피 중간값이 180자쯤)
EASY_STEP_CHARS = 200


def _compact(text: str) -> str:
    return text.replace(" ", "")


def hard_by_name(name: str) -> bool:
    compact = _compact(name)
    if any(word in compact for word in HARD_NAME_WORDS):
        return True
    if ROLL_WORD in compact and not any(w in compact for w in ROLL_EXCEPTIONS):
        return True
    return compact.endswith(KIMCHI_ENDING) and not compact.endswith(KIMCHI_EXCEPTIONS)


def hard_by_steps(steps: Iterable[str]) -> bool:
    text = SOAKING.sub(" ", " ".join(steps))
    if any(word in text for word in HARD_STEP_WORDS):
        return True
    return any(int(m.group(1)) >= 1 for m in LONG_TIME.finditer(text))


def cook_effort(
    name: str,
    *,
    buy_count: int,
    steps: Iterable[str] = (),
    prep_minutes: int | None = None,
    tags: Iterable[str] = (),
) -> int:
    """만들기 난이도 (EASY, NORMAL, HARD).

    buy_count는 살 재료 수(양념·물 제외), steps는 조리 순서 글, prep_minutes는 조리 시간(분)이에요.
    """
    tags = set(tags)
    if TAG_HARD in tags:
        return HARD
    if TAG_EASY in tags:
        return EASY
    steps = [s for s in steps if s]
    if (
        hard_by_name(name)
        or hard_by_steps(steps)
        or (prep_minutes or 0) >= HARD_PREP_MINUTES
        or buy_count >= HARD_BUY_COUNT
    ):
        return HARD
    compact = _compact(name)
    extra = (
        any(word in text for word in EFFORT_WORDS for text in (name, *steps))
        or any(word in compact for word in NOT_EASY_NAME_WORDS)
        or compact.endswith(NOT_EASY_ENDINGS)
    )
    if (
        not extra
        and buy_count <= EASY_BUY_COUNT
        and (prep_minutes is None or prep_minutes <= EASY_PREP_MINUTES)
        and sum(len(s) for s in steps) <= EASY_STEP_CHARS
    ):
        return EASY
    return NORMAL
