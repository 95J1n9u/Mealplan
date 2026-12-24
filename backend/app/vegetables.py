"""메뉴에 든 채소 양(g) 세기. 식단에 채소가 끼니마다 들어가게 하는 데 써요.

재료 표에 식이섬유·비타민 값이 없어서, 채소 양으로 대신 봐요. 채소·버섯·해조류·김치를 세고
과일, 감자·고구마, 양념으로 조금 쓰는 향신 채소(마늘·파·생강·고추)는 빼요.
"""

from collections.abc import Iterable

VEG_AISLE = "veg"
# 해산물 코너에 있지만 채소처럼 먹는 해조류
SEAWEEDS = ("미역", "다시마", "김류", "톳", "파래", "매생이", "꼬시래기", "모자반")
# 채소 코너에 있지만 채소로 세지 않는 것: 향신 채소, 감자·고구마, 과일
NOT_VEG = (
    "마늘_구근", "마늘_ ", "생강", "파_", "고추_빨간색", "고추_풋고추", "고추_청양고추", "고추냉이",
    "감자", "고구마_생것", "고구마_분질", "고구마_점질", "고구마_찐것", "고구마_구운것",
    "레몬", "라임", "배_", "사과", "바나나", "대추", "파인애플", "오렌지", "아보카도", "블루베리",
    "키위", "포도", "딸기", "참외", "감_", "자두", "복숭아", "수박", "크랜베리", "멜론", "오미자",
    "자몽", "무화과", "귤", "망고", "체리", "석류", "매실", "유자", "살구", "밤_", "은행",
)  # fmt: skip
# 말린 채소·해조류는 불리면 이만큼 늘어요
DRIED_FACTOR = 8.0


def is_vegetable(food_name: str, aisle_code: str) -> bool:
    if food_name.startswith(SEAWEEDS):
        return True
    return aisle_code == VEG_AISLE and not food_name.startswith(NOT_VEG)


def veg_grams(ingredients: Iterable[tuple[str, str, float]]) -> float:
    """1인분에 든 채소 양. ingredients: (재료 이름, 코너, g)."""
    total = 0.0
    for name, aisle, grams in ingredients:
        if is_vegetable(name, aisle):
            total += (grams or 0.0) * (DRIED_FACTOR if name.endswith("말린것") else 1.0)
    return total
