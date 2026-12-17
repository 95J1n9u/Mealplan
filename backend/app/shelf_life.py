"""재료 보관 기간: 산 날부터 냉장고에서 며칠 먹을 수 있는지, 냉동해 둘 수 있는지.

한 주 장을 한 번에 본다고 보고 식단을 짤 때 써요.
- 냉장 기간이 짧고 냉동이 어려운 재료(콩나물·상추·두부 등)는 앞쪽 날에 쓰게 해요.
- 고기·생선은 냉장 기간이 짧지만 산 날 냉동해 두면 한 주 넘게 써요 (장보기에 냉동 보관을 알려줘요).
- 앞 식단에서 남은 재료는 보관 기간 안일 때만 다음 식단에서 써요.

이름 말(재료 이름 앞부분)과 매대(aisle)로 넓게 어림해요. 실제 기간은 제품·보관 상태마다 달라요.
"""

from dataclasses import dataclass
from datetime import date, timedelta

# 냉동해 두면 이만큼(일) 쓴다고 봐요
FREEZER_DAYS = 30
# 냉장으로 이만큼(일) 넘게 두는 재료는 남아도 낭비로 치지 않아요 (다진마늘·양파·감자·양념 등)
LONG_KEEP_DAYS = 14


@dataclass(frozen=True)
class ShelfLife:
    fridge_days: int  # 산 날부터 냉장(또는 실온)으로 먹을 수 있는 날 수
    freezable: bool = False  # 산 날 나눠 냉동해 두기 좋은 재료

    @property
    def long_keep(self) -> bool:
        """냉장(또는 실온)으로 2주 넘게 두는 재료. 남아도 다음 식단에서 쓰니 낭비로 치지 않아요."""
        return self.fridge_days >= LONG_KEEP_DAYS

    @property
    def usable_days(self) -> int:
        """냉동까지 생각해 산 날부터 쓸 수 있는 날 수."""
        return max(self.fridge_days, FREEZER_DAYS) if self.freezable else self.fridge_days


# (이름에 든 말, 보관 기간). 위에서부터 먼저 맞는 것을 써요.
RULES: tuple[tuple[tuple[str, ...], ShelfLife], ...] = (
    # 오래 두는 것: 말린 것·가루·통조림·면·곡물·양념류
    (
        ("말린", "분말", "가루", "통조림", "볶은것", "젓갈", "액젓", "건조"),
        ShelfLife(180),
    ),
    (("김류", "다시마", "미역류_미역_전체_말린"), ShelfLife(180)),
    (("김치", "단무지", "쌈무", "초절임", "장아찌"), ShelfLife(30)),
    # 이름 말이 겹치는 것을 먼저 (어묵 → 묵, 쌀밥 → 즉석밥)
    (("어묵", "게맛살"), ShelfLife(7, freezable=True)),
    (("밥",), ShelfLife(180)),  # 즉석밥으로 사요
    (("육수",), ShelfLife(5, freezable=True)),
    (("달걀_삶은", "메추리알_삶은", "찐것"), ShelfLife(5)),
    # 빨리 상하는 채소
    (("콩나물", "숙주"), ShelfLife(3)),
    (
        (
            "상추",
            "들깨_잎",
            "시금치",
            "부추",
            "쑥갓",
            "미나리",
            "청경채",
            "케일",
            "참나물",
            "취나물",
            "얼갈이",
            "열무",
            "바질",
            "어린잎",
            "무순",
            "싹",
            "치커리",
            "돌나물",
            "세발나물",
            "달래",
            "냉이",
            "쑥_",
            "아욱",
            "근대",
            "봄동",
            "고구마_줄기",
            "고구마_잎",
            "호박_잎",
            "파슬리",
        ),
        ShelfLife(4),
    ),
    (("버섯",), ShelfLife(5)),
    (("두부", "순두부", "유부", "묵"), ShelfLife(4)),
    # 오래 가는 채소·과일 ("양파"가 "파_"보다 먼저 맞게 위에 둬요)
    (
        ("양파", "감자", "고구마", "당근", "마늘", "생강", "호박_단호박", "사과", "배_", "레몬"),
        ShelfLife(21),
    ),
    (("파_", "쪽파", "아스파라거스", "브로콜리", "꽈리고추"), ShelfLife(6)),
    (
        (
            "오이",
            "호박_애호박",
            "호박_쥬키니",
            "가지",
            "파프리카",
            "피망",
            "토마토",
            "고추",
            "셀러리",
            "완두_생",
            "옥수수",
            "고사리",
            "도라지",
            "더덕",
        ),
        ShelfLife(7),
    ),
    (("바나나", "딸기", "블루베리", "복숭아", "자두", "포도_생", "키위"), ShelfLife(5)),
    (("양배추", "배추", "무_", "무청", "콜라비", "연근", "우엉", "마_"), ShelfLife(14)),
    # 고기·생선·해산물: 냉장은 짧고 냉동해 두기 좋아요
    (("닭", "오리"), ShelfLife(2, freezable=True)),
    (
        ("돼지고기", "소고기", "소 부산물", "돼지 부산물"),
        ShelfLife(3, freezable=True),
    ),
    (("햄", "소시지", "베이컨"), ShelfLife(7, freezable=True)),
    (("달걀", "메추리알"), ShelfLife(21)),
    (("우유", "두유", "생크림"), ShelfLife(7)),
    (("요거트", "요구르트"), ShelfLife(10)),
    (("치즈",), ShelfLife(21)),
    (("버터",), ShelfLife(60, freezable=True)),
    (
        ("떡", "만두피", "식빵", "또띠아", "생것_면", "칼국수", "우동", "중국국수"),
        ShelfLife(5, True),
    ),
)

# 이름 규칙에 안 맞으면 매대로 어림해요
AISLE_DEFAULTS = {
    "veg": ShelfLife(7),
    "meat": ShelfLife(3, freezable=True),
    "seafood": ShelfLife(2, freezable=True),
    "dairy_egg": ShelfLife(7),
    "grain": ShelfLife(90),
    "sauce": ShelfLife(90),
    "frozen": ShelfLife(60, freezable=True),
    "etc": ShelfLife(60),
}


# 오래 두는 것(말린 것 등)은 매대보다 먼저 봐요
LONG_KEEP_RULES = 2


def shelf_life(name_ko: str, aisle_code: str | None = None) -> ShelfLife:
    """재료 이름(foods.name_ko)과 매대로 보관 기간을 어림해요."""
    for words, life in RULES[:LONG_KEEP_RULES]:
        if any(w in name_ko for w in words):
            return life
    # 생선·해산물은 산지 이름("충무_평균")에 채소 말이 섞여서 매대로 먼저 정해요
    if aisle_code == "seafood" and not any(w in name_ko for w in ("어묵", "게맛살", "통조림")):
        return AISLE_DEFAULTS["seafood"]
    for words, life in RULES[LONG_KEEP_RULES:]:
        if any(w in name_ko for w in words):
            return life
    return AISLE_DEFAULTS.get(aisle_code or "", ShelfLife(7))


def keep_tip(life: ShelfLife) -> str | None:
    """장보기 목록에 붙이는 보관 안내. 일주일 안에 상할 수 있는 재료만 알려줘요."""
    if life.fridge_days >= 7:
        return None
    if life.freezable:
        return f"냉장 {life.fridge_days}일 · 늦게 먹을 양은 산 날 냉동"
    return f"{life.fridge_days}일 안에 먹기"


def last_usable_day(bought_on: date, life: ShelfLife) -> date:
    """산 날부터 세어 먹을 수 있는 마지막 날 (냉동해 두는 재료는 냉동 기간까지)."""
    return bought_on + timedelta(days=life.usable_days - 1)
