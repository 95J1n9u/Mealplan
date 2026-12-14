"""끼니 틀: 하루 끼니 수별 끼니 이름·칼로리 비율, 끼니에 들어갈 메뉴 역할 조합.

숫자는 명세서 "1. 끼니 틀"의 기본값이에요. 나중에 바꿀 수 있게 상수로만 둬요.
"""

from dataclasses import dataclass


@dataclass(frozen=True)
class SlotSpec:
    label: str
    kind: str  # meal / snack
    kcal_share: float


DAY_TEMPLATES: dict[int, tuple[SlotSpec, ...]] = {
    2: (SlotSpec("점심", "meal", 0.50), SlotSpec("저녁", "meal", 0.50)),
    3: (
        SlotSpec("아침", "meal", 0.25),
        SlotSpec("점심", "meal", 0.40),
        SlotSpec("저녁", "meal", 0.35),
    ),
    4: (
        SlotSpec("아침", "meal", 0.22),
        SlotSpec("점심", "meal", 0.35),
        SlotSpec("저녁", "meal", 0.30),
        SlotSpec("운동 후 간식", "snack", 0.13),
    ),
    5: (
        SlotSpec("아침", "meal", 0.20),
        SlotSpec("간식", "snack", 0.10),
        SlotSpec("점심", "meal", 0.30),
        SlotSpec("운동 후 간식", "snack", 0.12),
        SlotSpec("저녁", "meal", 0.28),
    ),
}

# 끼니별 칼로리 비율은 ±10%p 안을 지키라는 약한 조건이에요 (최적화 벌점).
SHARE_BAND = 0.10

# (역할, 최소 개수, 최대 개수)
Pattern = tuple[tuple[str, int, int], ...]

MEAL_PATTERNS: tuple[Pattern, ...] = (
    (("staple", 1, 1), ("main", 1, 1), ("side", 1, 2), ("soup", 0, 1)),
    (("one_dish", 1, 1), ("side", 0, 1)),
)
SNACK_PATTERNS: tuple[Pattern, ...] = ((("snack", 1, 2),),)

MAX_ITEMS_PER_MEAL = 4

# 단백질 보충 메뉴 태그. 목표를 못 맞추면 간식(없으면 저녁)에 하나 넣고 다시 풀어요.
PROTEIN_BOOST_TAG = "protein_boost"


def day_template(meals_per_day: int) -> tuple[SlotSpec, ...]:
    if meals_per_day not in DAY_TEMPLATES:
        raise ValueError(f"하루 끼니 수는 2~5여야 해요: {meals_per_day}")
    return DAY_TEMPLATES[meals_per_day]


def patterns_for(kind: str) -> tuple[Pattern, ...]:
    return MEAL_PATTERNS if kind == "meal" else SNACK_PATTERNS
