"""낯선 메뉴 판정: 요리 대회 레시피처럼 집에서 잘 안 해 먹는 메뉴.

식약처 레시피(source=mfds)에는 "딸기소스닭가슴살채소무침", "사과 새우 북엇국"처럼 과일·소스를
섞거나 이름이 긴 창작 요리가 많아요. 이런 메뉴는 식단에서 아주 가끔만 나오게 가중치를 낮춰요.

- 이름에 창작 요리 말(곁들인, 소스, 퓨전, &, + 등)이나 낯선 재료(오미자, 비트, 발사믹 등)가
  있으면 낯설어요.
- 밥·반찬·국에 과일이 들어간 이름이면 낯설어요 (간식은 과일이 흔해서 괜찮아요).
- 식약처 레시피는 이름이 길면(띄어쓰기 빼고 10자 이상) 낯설어요. 직접 작성(own)·농식품부(mafra)
  메뉴는 흔한 집밥이라 이름 길이는 보지 않아요.

메뉴 이름으로 넓게 거르고, 사람이 검수 시트 tags로 바로잡을 수 있어요.
"""

from collections.abc import Iterable

# 검수 시트의 tags에 넣으면 자동 판정보다 우선해요.
TAG_FAMILIAR = "익숙한메뉴"
TAG_UNUSUAL = "낯선메뉴"

# 창작 요리에 흔한 말
CREATIVE_WORDS = (
    "곁들인",
    "소스",
    "퓨전",
    "퓨레",
    "&",
    "+",
    "(",
    "향의",
    "향을",
    "룰룰",
    "봄날의",
    "알록달록",
    "별미",
    "영양",
    "웰빙",
    "건강",
    "저염",
    "저나트륨",
    "한입",
    "컵",
    "돌구이",
    "카나페",
    "나가사키",
    "다마고",
    "타콤",
    "미네스트로네",
    "웰링턴",
)
# 집밥에 잘 안 쓰는 재료
RARE_FOOD_WORDS = (
    "오미자",
    "비트",
    "발사믹",
    "로즈마리",
    "녹차",
    "와인",
    "함초",
    "수삼",
    "민들레",
    "콜라비",
    "케일",
    "무화과",
    "곰피",
    "머위",
    "흑임자",
    "유자",
    "견과류",
    "크림치즈",
    "미숫가루",
    "보양",
)
# 밥·반찬·국 이름에 있으면 낯선 것 (간식에는 흔해요): 과일, 유제품, 견과
FRUIT_WORDS = (
    "요구르트",
    "요거트",
    "두유",
    "호두",
    "과일",
    "딸기",
    "스트로베리",
    "수박",
    "참외",
    "자두",
    "사과",
    "파인애플",
    "바나나",
    "홍시",
    "단감",
    "키위",
    "망고",
)
# 흔한 소스라서 "소스"로 치지 않는 말
COMMON_SAUCES = ("굴소스",)
# 과일이 흔한 역할
FRUIT_OK_ROLES = ("snack",)
# 식약처 레시피 이름이 이보다 길면(띄어쓰기 빼고) 낯설어요.
LONG_NAME = 10
FAMILIAR_SOURCES = ("own", "mafra")


def is_unusual(name: str, slot_role: str, source: str, tags: Iterable[str] = ()) -> bool:
    tags = set(tags)
    if TAG_UNUSUAL in tags:
        return True
    if TAG_FAMILIAR in tags:
        return False
    compact = name.replace(" ", "")
    for sauce in COMMON_SAUCES:
        compact = compact.replace(sauce, "굴양념")
    if any(word in compact for word in CREATIVE_WORDS + RARE_FOOD_WORDS):
        return True
    if slot_role not in FRUIT_OK_ROLES and any(word in compact for word in FRUIT_WORDS):
        return True
    return source not in FAMILIAR_SOURCES and len(compact) >= LONG_NAME
