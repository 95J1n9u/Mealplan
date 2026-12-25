"""끼니 틀: 하루 끼니 수별 끼니 이름·칼로리 비율, 끼니에 들어갈 메뉴 역할 조합.

숫자는 명세서 "1. 끼니 틀"의 기본값이에요. 나중에 바꿀 수 있게 상수로만 둬요.
"""

from collections import Counter
from dataclasses import dataclass

from app.planner.types import NEED_BREAKFAST, NEED_LUNCHBOX


@dataclass(frozen=True)
class SlotSpec:
    label: str
    kind: str  # breakfast / meal / snack
    kcal_share: float


DAY_TEMPLATES: dict[int, tuple[SlotSpec, ...]] = {
    2: (SlotSpec("점심", "meal", 0.50), SlotSpec("저녁", "meal", 0.50)),
    # 아침은 가볍게 하루의 22% (예전 25%에서 아침이 하루의 30% 넘게 나왔어요, 2026-12-22 검수)
    3: (
        SlotSpec("아침", "breakfast", 0.22),
        SlotSpec("점심", "meal", 0.41),
        SlotSpec("저녁", "meal", 0.37),
    ),
    4: (
        SlotSpec("아침", "breakfast", 0.22),
        SlotSpec("점심", "meal", 0.35),
        SlotSpec("저녁", "meal", 0.30),
        SlotSpec("간식", "snack", 0.13),
    ),
    5: (
        SlotSpec("아침", "breakfast", 0.20),
        SlotSpec("오전 간식", "snack", 0.10),
        SlotSpec("점심", "meal", 0.30),
        SlotSpec("오후 간식", "snack", 0.12),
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
# 아침은 가볍게 3가지까지: 밥 + 국 (+ 반찬), 밥 + 단백질 반찬 (+ 반찬), 한 그릇 요리 하나
BREAKFAST_PATTERNS: tuple[Pattern, ...] = (
    (("staple", 1, 1), ("soup", 1, 1), ("side", 0, 1)),
    (("staple", 1, 1), ("main", 1, 1), ("side", 0, 1)),
    (("one_dish", 1, 1),),
)
SNACK_PATTERNS: tuple[Pattern, ...] = ((("snack", 1, 2),),)

# 1인 가구 식단(solo): 혼자 매 끼니 여러 가지를 만들기 어려워서 한 끼에 밥 + 메인 하나
# (+ 간단한 반찬 하나), 밥 + 든든한 찌개 하나(+ 반찬 하나), 또는 한 그릇 요리예요.
# 주반찬과 국을 같이 두지는 않아요. 찌개 틀은 2026-12-25에 더했어요: 국을 아침에만 두는데 아침은
# "먹고 기록"이라, 국·찌개 201개가 한 번도 안 나왔어요. 만드는 가짓수는 그대로예요.
STEW_PATTERN: Pattern = (("staple", 1, 1), ("soup", 1, 1), ("side", 0, 1))
SOLO_MEAL_PATTERNS: tuple[Pattern, ...] = (
    (("staple", 1, 1), ("main", 1, 1), ("side", 0, 1)),
    STEW_PATTERN,
    (("one_dish", 1, 1), ("side", 0, 1)),
)
SOLO_BREAKFAST_PATTERNS: tuple[Pattern, ...] = (
    (("staple", 1, 1), ("soup", 1, 1)),
    (("staple", 1, 1), ("main", 1, 1)),
    (("one_dish", 1, 1),),
)

# 메뉴는 1인분으로만 넣어서 많이 먹는 목표는 메뉴가 하나 더 필요해요 (2026-12-22, 4 → 5)
MAX_ITEMS_PER_MEAL = 5

# 기본 밥(흰쌀밥·현미밥·보리밥) 태그. 식사의 주식은 이 밥 위주로 고르고, 한 주 횟수 제한이 없어요.
PLAIN_RICE_TAG = "기본밥"
# 기본 밥은 즉석밥(햇반 210g) 한 개, 큰 공기(300g) 한 개, 두 개(420g)로만 먹어요.
# 나눠 먹기 어려워서 통째로 먹게 해요. 210g 하나만이면 많이 먹는 목표(2200·3200kcal)에서
# 30개 목표 × 3일 중 3일이 벗어났고, 두 개(420g)까지 두면 모두 허용 오차 안이었어요.
# 하루 두 끼면 한 끼 양이 많아 두 개가 자주 나와서(2026-12) 큰 공기를 넣었어요.
# 넣은 뒤 2끼 식단의 두 개는 26% → 5%, 허용 오차 안인 날은 98.3% → 99.4%.
# 2026-12-22: 메뉴는 1인분으로만 넣기로 해서 두 개(420g)는 뺐어요 (모자라면 메뉴를 하나 더).
# 적게 먹는 목표(1400kcal 등)는 1인분 반찬만으로 넘치기 쉬워서 작은 공기(130g)를 더했어요.
RICE_BOWL_G = (210.0, 300.0, 130.0)
# 크기마다 벌점 (칼로리 허용 오차 1 = ±5%). 한 개가 기본, 큰 공기·작은 공기는 조금.
# 즉석밥 두 개는 쓰지 않아요: 열량이 많은 사람은 간식 끼니를 더해요 (SNACK_AUTO_MIN_KCAL)
RICE_BOWL_PENALTY = (0.0, 0.15, 0.1)


def rice_portion_choices(tags, serving_g: float | None) -> tuple[float, ...]:
    """기본 밥이면 즉석밥 크기(한 개·큰 공기·작은 공기)를 인분으로 바꿔 돌려줘요. 아니면 빈 튜플."""
    if PLAIN_RICE_TAG not in tags or not serving_g:
        return ()
    return tuple(g / serving_g for g in RICE_BOWL_G)


# 단백질 보충 메뉴 태그. 목표를 못 맞추면 간식(없으면 저녁)에 하나 넣고 다시 풀어요.
PROTEIN_BOOST_TAG = "protein_boost"


BREAKFAST_LABEL = "아침"
LUNCH_LABEL = "점심"


def label_needs(label: str, lunchbox: bool = False) -> frozenset[str]:
    """끼니 이름에서 오는 조건: 아침은 아침에 맞는 메뉴, 도시락이면 점심은 싸기 좋은 메뉴."""
    if label == BREAKFAST_LABEL:
        return frozenset({NEED_BREAKFAST})
    if lunchbox and label == LUNCH_LABEL:
        return frozenset({NEED_LUNCHBOX})
    return frozenset()


# 하루 세 끼에 이 열량 이상이면 간식 끼니를 하나 넣어요 (점심·저녁 한 끼가 1000kcal 가까이 몰려
# 즉석밥 두 개가 되던 문제, 2026-12-24). 4끼 틀은 아침·점심·저녁 번호가 3끼와 같아요.
SNACK_AUTO_MIN_KCAL = 2300.0


def planned_meals(meals_per_day: int, kcal: float) -> int:
    """식단에 쓸 끼니 수: 3끼인데 열량이 많으면 간식을 더해 4끼로."""
    return 4 if meals_per_day == 3 and kcal >= SNACK_AUTO_MIN_KCAL else meals_per_day


def day_template(meals_per_day: int) -> tuple[SlotSpec, ...]:
    if meals_per_day not in DAY_TEMPLATES:
        raise ValueError(f"하루 끼니 수는 2~5여야 해요: {meals_per_day}")
    return DAY_TEMPLATES[meals_per_day]


def patterns_for(kind: str, solo: bool = False) -> tuple[Pattern, ...]:
    if kind == "breakfast":
        return SOLO_BREAKFAST_PATTERNS if solo else BREAKFAST_PATTERNS
    if kind == "snack":
        return SNACK_PATTERNS
    return SOLO_MEAL_PATTERNS if solo else MEAL_PATTERNS


def max_dishes(solo: bool) -> int:
    """한 끼에 밥을 뺀 메뉴 수 (목표를 맞추느라 더 넣을 때도 되도록 이만큼까지)."""
    return 3 if solo else 4


def fits_pattern(roles: list[str], kind: str, solo: bool = False) -> bool:
    """메뉴 역할 목록이 끼니 틀의 역할 조합 중 하나에 맞는지 봐요."""
    if not 1 <= len(roles) <= MAX_ITEMS_PER_MEAL:
        return False
    counts = Counter(roles)
    for pattern in patterns_for(kind, solo):
        allowed = {role: (lo, hi) for role, lo, hi in pattern}
        if all(role in allowed for role in counts) and all(
            lo <= counts.get(role, 0) <= hi for role, (lo, hi) in allowed.items()
        ):
            return True
    return False


def fits_template(
    roles_and_tags: list[tuple[str, frozenset[str]]], kind: str, solo: bool = False
) -> bool:
    """끼니 틀에 맞는지. 단백질 보충 메뉴 하나는 틀 밖에 더 넣어도 돼요.

    최적화가 단백질 보충 자리를 더하는 것과 같은 규칙이에요.
    """
    roles = [role for role, _ in roles_and_tags]
    if fits_pattern(roles, kind, solo):
        return True
    for i, (_, tags) in enumerate(roles_and_tags):
        if PROTEIN_BOOST_TAG in tags and len(roles) <= MAX_ITEMS_PER_MEAL:
            rest = roles[:i] + roles[i + 1 :]
            if rest and fits_pattern(rest, kind, solo):
                return True
    return False
