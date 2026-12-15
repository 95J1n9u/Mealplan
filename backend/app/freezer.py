"""밀프렙용 냉동 추천 판정 (명세서: 7. 밀프렙).

밀프렙 반복 끼니에는 냉동해 두고 먹기 좋은 메뉴만 넣어요. 녹이면 물러지거나 물이 생기는 것
(생채소·샐러드, 찬 음식, 달걀 요리, 두부, 묵, 면, 튀김, 마요네즈·요구르트, 김치·장아찌 같은 절임)은
냉동 비추천이에요. 메뉴 이름과 재료로 넓게 거르고, 사람이 태그로 바로잡을 수 있어요.
애매하면 비추천 쪽으로 잡아요 (추천 메뉴가 줄어도 녹였을 때 못 먹는 것보다 나아요).
"""

from collections.abc import Iterable

# 검수 시트의 tags에 넣으면 자동 판정보다 우선해요.
TAG_FREEZE_OK = "냉동추천"
TAG_FREEZE_NO = "냉동비추천"

# 메뉴 이름에 들어 있으면 비추천
NAME_WORDS = (
    # 생채소·샐러드·무침
    "샐러드",
    "생채",
    "겉절이",
    "무침",
    "냉",
    "쌈",
    "회",
    "초밥",
    "김밥",
    "카나페",
    # 김치·절임 (냉장 보관 반찬이에요)
    "김치",
    "깍두기",
    "동치미",
    "소박이",
    "장아찌",
    "피클",
    # 면·수제비
    "면",
    "국수",
    "국시",
    "파스타",
    "스파게티",
    "우동",
    "수제비",
    "라비올리",
    "잡채",
    "소바",
    # 튀김
    "튀김",
    "까스",
    "커틀릿",
    "깐풍",
    "탕수",
    "강정",
    "크로켓",
    # 달걀·두부
    "계란",
    "달걀",
    "오믈렛",
    "알찜",
    "두부",
    # 유제품·음료·디저트
    "요구르트",
    "요거트",
    "푸딩",
    "쉐이크",
    "셰이크",
    "라떼",
    "주스",
    "스무디",
)
# 이름이 이것으로 끝나면 김치·절임이 아니라 끓인 요리라서 위 김치 단어를 무시해요.
COOKED_ENDINGS = ("찌개", "찜", "국", "탕", "볶음밥", "전", "볶음", "조림", "덮밥", "죽")
PICKLE_WORDS = ("김치", "깍두기", "동치미", "소박이", "장아찌", "피클")

# 재료 이름(식약처 이름의 첫 단계)과 1인분 g 기준: 이만큼 이상 들어가면 비추천
FOOD_LIMITS = {
    "두부": 10.0,
    "순두부": 10.0,
    "연두부": 10.0,
    "달걀": 30.0,
    "메추리알": 20.0,
    "마요네즈": 5.0,
    "플레인요거트": 20.0,
    "요구르트": 20.0,
    "상추": 15.0,
    "양상추": 15.0,
    "치커리": 15.0,
    "무순": 10.0,
    "오이": 20.0,
    "국수": 10.0,
    "파스타": 10.0,
    "라면": 10.0,
    "당면": 10.0,
    "쌀국수": 10.0,
    "녹두묵": 20.0,
    "도토리묵": 20.0,
    "청포묵": 20.0,
    "메밀묵": 20.0,
}


def short_food_name(name: str) -> str:
    return name.split("_")[0]


def is_freezable(
    name: str, ingredients: Iterable[tuple[str, float]], tags: Iterable[str] = ()
) -> bool:
    """ingredients는 (식약처 재료 이름, 1인분 g). 태그가 있으면 태그대로예요."""
    tags = set(tags)
    if TAG_FREEZE_NO in tags:
        return False
    if TAG_FREEZE_OK in tags:
        return True
    compact = name.replace(" ", "")
    cooked = compact.endswith(COOKED_ENDINGS)
    for word in NAME_WORDS:
        if word in compact and not (cooked and word in PICKLE_WORDS):
            return False
    for food, grams in ingredients:
        limit = FOOD_LIMITS.get(short_food_name(food))
        if limit is not None and grams >= limit:
            return False
    return True
