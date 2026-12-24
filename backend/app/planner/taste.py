"""입맛: 사용자가 좋아하거나 별로라고 한 메뉴로 메뉴 고르기 가중치를 만들어요. AI를 쓰지 않아요.

가입할 때 3단계로 골라요.
1. 골고루 섞은 메뉴 (`first_round`): 단백질 재료·조리 종류·분류가 최대한 겹치지 않게.
2. 비슷한 메뉴 + 가려내는 메뉴 (`second_round`): 좋아한 메뉴와 특징이 닮은 것 반,
   아직 물어보지 않은 특징을 가진 것 반.
3. 요약 (`summary`)과 하루 식단 예시 (서비스가 이 입맛으로 하루를 짜요).

입맛은 거르는 조건이 아니라 가중치예요 (`Taste.weight`).
별로라고 한 메뉴도 덜 나올 뿐 빠지지는 않아요.
메뉴 점수(-1~1)는 바꾸기·먹은 메뉴로 계속 조금씩 고쳐요 (`nudge`).

메뉴 특징: 단백질 재료(닭·돼지·소·생선·해물·두부·달걀), 조리 종류(구이·볶음·조림·국물 등),
분류(양식·중식·일식. 한식은 대부분이라 빼요), 매운맛, 한 그릇 모양(덮밥·볶음밥·면·샐러드).
특징 점수는 그 특징을 가진 메뉴 점수의 평균인데, 메뉴가 적으면 0 쪽으로 줄여요
(한 개만 보고 단정하지 않게).
"""

import math
import random
from collections.abc import Iterable, Mapping
from dataclasses import dataclass, field

from app.planner.combo import cook_type, protein_family
from app.planner.templates import PLAIN_RICE_TAG, PROTEIN_BOOST_TAG
from app.planner.types import Dish

# 가입할 때 고른 메뉴 점수
LIKE_SCORE = 1.0
DISLIKE_SCORE = -1.0
# 바꾸기로 뺀 메뉴, 새로 고른 메뉴, 먹은 걸로 직접 고른 메뉴
SWAP_OUT_DELTA = -0.3
SWAP_IN_DELTA = 0.3
EATEN_DELTA = 0.2
# 가중치 = exp(메뉴 점수 × DISH_WEIGHT + 특징 점수 평균 × FEATURE_WEIGHT), 범위 안으로 자름
DISH_WEIGHT = 1.2
# (1.0은 너무 약해서 입맛을 골라도 식단이 거의 안 바뀌었어요: 좋아하는 특징 62%→63%. 2.5면 76%)
FEATURE_WEIGHT = 2.5
MIN_WEIGHT = 0.1
MAX_WEIGHT = 6.0
# 특징 점수를 0 쪽으로 줄이는 정도 (가상의 0점 메뉴 수)
FEATURE_PRIOR = 2.0
# 요약에 보여 줄 특징 점수 기준
SUMMARY_MIN = 0.25
SUMMARY_ORDER = {"fam": 0, "cook": 1, "style": 2, "cui": 3, "spicy": 4}

# 고르기 화면에 보여 줄 메뉴 역할과 개수
FIRST_ROUND_QUOTA = (("main", 4), ("one_dish", 3), ("soup", 3), ("side", 2))
SECOND_ROUND_SIZE = 12
# 1단계에서 보여 줄 메뉴: 익숙한 메뉴 태그가 있으면 우선
FAMILIAR_TAG = "익숙한메뉴"

FAMILY_LABELS = {
    "chicken": "닭고기",
    "pork": "돼지고기",
    "beef": "소고기",
    "fish": "생선",
    "seafood": "해산물",
    "tofu": "두부",
    "egg": "달걀",
}
CUISINE_LABELS = {"korean": "한식", "western": "양식", "chinese": "중식", "japanese": "일식"}
# 한 그릇 모양: 태그 → 이름
STYLE_TAGS = {
    "덮밥": "덮밥",
    "볶음밥": "볶음밥",
    "국수": "면 요리",
    "면": "면 요리",
    "샐러드": "샐러드",
}
SPICY_TAG = "매운맛"
SOFT_COOK_ENDINGS = ("무침", "나물")


def features(dish: Dish) -> frozenset[str]:
    """메뉴 특징. "fam:chicken", "cook:구이", "cui:korean", "spicy", "style:덮밥" 같은 모양."""
    out: set[str] = set()
    family = protein_family(dish)
    if family:
        out.add(f"fam:{family}")
    cook = cook_type(dish)
    if cook:
        out.add(f"cook:{cook}")
    elif dish.liquid:
        out.add("cook:국물")
    elif dish.name.replace(" ", "").endswith(SOFT_COOK_ENDINGS):
        out.add("cook:무침")
    # 한식은 메뉴 대부분이라 입맛을 가려내지 못해서 빼요.
    if dish.cuisine in CUISINE_LABELS and dish.cuisine != "korean":
        out.add(f"cui:{dish.cuisine}")
    if SPICY_TAG in dish.tags:
        out.add("spicy")
    for tag, label in STYLE_TAGS.items():
        if tag in dish.tags:
            out.add(f"style:{label}")
    return frozenset(out)


def feature_label(feature: str) -> str:
    kind, _, value = feature.partition(":")
    if kind == "fam":
        return f"{FAMILY_LABELS.get(value, value)} 요리"
    if kind == "cook":
        return "국물 요리" if value == "국물" else value
    if kind == "cui":
        return CUISINE_LABELS.get(value, value)
    if kind == "style":
        return value
    if feature == "spicy":
        return "매운 음식"
    return feature


def nudge(score: float, delta: float) -> float:
    return max(-1.0, min(1.0, score + delta))


@dataclass(frozen=True)
class Taste:
    """메뉴 점수(-1~1)와 거기서 나온 특징 점수. 비어 있으면 모든 메뉴 가중치가 1이에요."""

    dish_scores: Mapping[int, float] = field(default_factory=dict)
    feature_scores: Mapping[str, float] = field(default_factory=dict)

    def feature_score(self, dish: Dish) -> float:
        values = [self.feature_scores[f] for f in features(dish) if f in self.feature_scores]
        return sum(values) / len(values) if values else 0.0

    def cuisine_weight(self, cuisine: str) -> float:
        """끼니 나라 고르기 가중치. 중식·일식·양식을 좋아하면 그 나라 끼니가 더 자주 나와요."""
        score = self.feature_scores.get(f"cui:{cuisine}", 0.0)
        return max(MIN_WEIGHT, min(MAX_WEIGHT, math.exp(FEATURE_WEIGHT * score)))

    def weight(self, dish: Dish) -> float:
        s = DISH_WEIGHT * self.dish_scores.get(dish.id, 0.0)
        s += FEATURE_WEIGHT * self.feature_score(dish)
        return max(MIN_WEIGHT, min(MAX_WEIGHT, math.exp(s)))


def build_taste(dish_scores: Mapping[int, float], catalog: Iterable[Dish]) -> Taste:
    """메뉴 점수로 특징 점수를 계산해요. catalog에 없는 메뉴 점수는 특징 계산에서 빼요."""
    scores = {int(k): float(v) for k, v in dish_scores.items() if v}
    if not scores:
        return Taste()
    sums: dict[str, float] = {}
    counts: dict[str, int] = {}
    for d in catalog:
        s = scores.get(d.id)
        if s is None:
            continue
        for f in features(d):
            sums[f] = sums.get(f, 0.0) + s
            counts[f] = counts.get(f, 0) + 1
    feature_scores = {f: sums[f] / (counts[f] + FEATURE_PRIOR) for f in sums}
    return Taste(scores, feature_scores)


# AI 요청에 넘길 메뉴 수와 점수 기준
AI_TASTE_IDS = 30
AI_TASTE_MIN = 0.3


def taste_ids(taste: Taste | None, *, liked: bool) -> list[int]:
    """AI 요청에 넘길 좋아하는(liked) 또는 별로인 메뉴 번호. 점수가 뚜렷한 것부터."""
    if taste is None:
        return []
    sign = 1 if liked else -1
    picked = [(s * sign, i) for i, s in taste.dish_scores.items() if s * sign >= AI_TASTE_MIN]
    return [i for _, i in sorted(picked, key=lambda x: (-x[0], x[1]))[:AI_TASTE_IDS]]


def onboarding_scores(liked: Iterable[int], disliked: Iterable[int]) -> dict[int, float]:
    out = {int(i): LIKE_SCORE for i in liked}
    out.update({int(i): DISLIKE_SCORE for i in disliked})
    return out


@dataclass(frozen=True)
class TasteSummary:
    likes: list[str]
    dislikes: list[str]


def summary(taste: Taste, likes: int = 4, dislikes: int = 3) -> TasteSummary:
    # 점수가 같으면 단백질 재료 → 조리 종류 → 모양·분류 순으로 보여 줘요.
    def order(f: str) -> int:
        return SUMMARY_ORDER.get(f.split(":")[0], len(SUMMARY_ORDER))

    items = taste.feature_scores.items()
    good = sorted(
        (kv for kv in items if kv[1] >= SUMMARY_MIN), key=lambda kv: (-kv[1], order(kv[0]))
    )
    bad = sorted(
        (kv for kv in items if kv[1] <= -SUMMARY_MIN), key=lambda kv: (kv[1], order(kv[0]))
    )
    return TasteSummary(
        [feature_label(f) for f, _ in good[:likes]], [feature_label(f) for f, _ in bad[:dislikes]]
    )


# ── 고르기 화면에 보여 줄 메뉴 ────────────────────────────────────


def _showable(d: Dish) -> bool:
    return PLAIN_RICE_TAG not in d.tags and PROTEIN_BOOST_TAG not in d.tags and not d.unusual


def _pick_diverse(
    pool: list[Dish], k: int, covered: set[str], rng: random.Random, prefer=None
) -> list[Dish]:
    """아직 안 나온 특징이 많은 메뉴부터 하나씩 골라요. 동점은 prefer가 높은 것, 그다음 무작위."""
    pool = list(pool)
    rng.shuffle(pool)
    out: list[Dish] = []
    for _ in range(min(k, len(pool))):
        best = max(
            pool,
            key=lambda d: (len(features(d) - covered), prefer(d) if prefer else 0.0),
        )
        pool.remove(best)
        out.append(best)
        covered |= features(best)
    return out


def first_round(candidates: Iterable[Dish], rng: random.Random) -> list[Dish]:
    """1단계: 역할별로 골고루, 특징이 최대한 겹치지 않게. 익숙한 메뉴를 먼저 써요."""
    by_role: dict[str, list[Dish]] = {}
    for d in candidates:
        if _showable(d):
            by_role.setdefault(d.slot_role, []).append(d)
    covered: set[str] = set()
    out: list[Dish] = []
    for role, k in FIRST_ROUND_QUOTA:
        pool = by_role.get(role, [])
        familiar = [d for d in pool if FAMILIAR_TAG in d.tags]
        out += _pick_diverse(familiar if len(familiar) >= k else pool, k, covered, rng)
    return out


def second_round(
    candidates: Iterable[Dish],
    liked: Iterable[int],
    disliked: Iterable[int],
    shown: Iterable[int],
    rng: random.Random,
    size: int = SECOND_ROUND_SIZE,
) -> list[Dish]:
    """2단계: 좋아한 메뉴와 닮은 메뉴 반, 아직 물어보지 않은 특징을 가진 메뉴 반.

    닮은 메뉴로 좋아하는 정도를 확인하고, 가려내는 메뉴로 1단계에서 못 본 입맛을 알아봐요.
    """
    pool = [d for d in candidates if _showable(d)]
    by_id = {d.id: d for d in pool}
    shown_ids = set(shown) | set(liked) | set(disliked)
    rest = [d for d in pool if d.id not in shown_ids]
    taste = build_taste(onboarding_scores(liked, disliked), pool)
    seen: set[str] = set()
    for i in shown_ids:
        if i in by_id:
            seen |= features(by_id[i])

    similar_k = size // 2 if taste.feature_scores else 0
    similar: list[Dish] = []
    if similar_k:
        ranked = sorted(rest, key=lambda d: (-taste.feature_score(d), rng.random()))
        families: dict[str | None, int] = {}
        for d in ranked:
            if taste.feature_score(d) <= 0 or len(similar) >= similar_k:
                break
            fam = protein_family(d)
            # 같은 단백질 재료만 잔뜩 나오지 않게 두 개까지
            if fam is not None and families.get(fam, 0) >= 2:
                continue
            families[fam] = families.get(fam, 0) + 1
            similar.append(d)
    taken = {d.id for d in similar}
    others = [d for d in rest if d.id not in taken]
    probe = _pick_diverse(
        others,
        size - len(similar),
        set(seen),
        rng,
        prefer=lambda d: FAMILIAR_TAG in d.tags,
    )
    out = similar + probe
    rng.shuffle(out)
    return out
