"""규칙 선택기: 역할별 후보에서 가중치를 둔 무작위 선택.

- 끼니 자리마다 후보를 몇 개 뽑고, 그중 무엇을 얼마나 쓸지는 최적화가 정해요.
- 같은 날 같은 메뉴는 안 나와요(최적화 조건). 한 주에 같은 메뉴는 2번까지예요.
- 최근(지난 식단)에 나온 메뉴는 가중치를 낮춰요.
- 장보기가 편하게: 이번 주에 이미 고른 메뉴와 재료가 겹치면 가중치를 높이고,
  새로 사야 하는 재료가 많을수록 가중치를 낮춰요 (재료는 장보기 이름으로 세요).
- 끼니 조건(need)이 있으면 그 조건에 맞는 메뉴만 뽑아요: 밀프렙 반복 끼니는 냉동 추천,
  아침은 아침에 맞는 메뉴, 도시락 점심은 싸기 좋은 메뉴.
- 쉬운 요리 위주(prefer_easy)면 보통 메뉴는 가중치를 낮춰 쉬운 메뉴가 훨씬 자주 나와요.
  어려운 메뉴는 후보 거르기(candidates.filter_candidates)에서 이미 빠져요.
- 난수 시드는 (user_id, start_date)로 정해 같은 입력이면 같은 결과가 나와요.
"""

import hashlib
import math
import random
from collections import Counter
from collections.abc import Iterable
from datetime import date

from app.cook_effort import EASY, NORMAL
from app.planner.optimizer import Choice
from app.planner.templates import PROTEIN_BOOST_TAG, Pattern, SlotSpec, patterns_for
from app.planner.types import Dish, PlanMeal, SlotNeeds, fits, shop_keys

MAX_PER_WEEK = 2
RECENT_WEIGHT = 0.3
OVERLAP_BONUS = 1.0
# 새로 사야 하는 재료 1개마다 가중치에 곱하는 값의 지수 (exp(-1.0) ≈ 0.37)
NEW_FOOD_PENALTY = 1.0
# 쉬운 요리 위주일 때 난이도별 가중치 (쉬움 1, 보통 0.25, 어려움 0.05)
EFFORT_WEIGHT = {EASY: 1.0, NORMAL: 0.25}
HARD_WEIGHT = 0.05
# 끼니 자리마다 최적화에 넘길 후보 메뉴 수
CANDIDATES_PER_CHOICE = 5


def seed_for(user_id: object, start_date: date) -> int:
    digest = hashlib.sha256(f"{user_id}:{start_date.isoformat()}".encode()).digest()
    return int.from_bytes(digest[:8], "big")


class RulePicker:
    def __init__(
        self,
        candidates_by_role: dict[str, list[Dish]],
        rng: random.Random,
        recent_ids: Iterable[int] = (),
        week_foods: Iterable = (),
        prefer_easy: bool = False,
    ) -> None:
        self.by_role = candidates_by_role
        self.rng = rng
        self.recent = set(recent_ids)
        self.week_counts: Counter[int] = Counter()
        # 이번 주에 살 재료 (장보기 이름). 바꾸기에서는 그 주의 다른 메뉴 재료로 미리 채워요.
        self.week_foods: set = set(week_foods)
        self.prefer_easy = prefer_easy

    # ── 하루 제안 ────────────────────────────────────────────────────

    def usable_patterns(self, kind: str, need: frozenset[str] = frozenset()) -> list[Pattern]:
        """꼭 들어가야 하는 역할마다 이번 주에 아직 쓸 수 있는 메뉴가 있는 끼니 틀만 골라요."""
        return [
            p
            for p in patterns_for(kind)
            if all(lo == 0 or self._available(role, need) for role, lo, _ in p)
        ]

    def _available(self, role: str, need: frozenset[str] = frozenset()) -> bool:
        return any(
            self.week_counts[d.id] < MAX_PER_WEEK and fits(d, need)
            for d in self.by_role.get(role, [])
        )

    def propose_day(
        self, specs: tuple[SlotSpec, ...], needs: SlotNeeds | None = None
    ) -> tuple[list[PlanMeal], list[Choice]]:
        """빈 끼니들과, 끼니 자리마다 후보 메뉴 몇 개를 만들어요. 최적화가 그중에서 골라요."""
        meals = [
            PlanMeal(slot_index=i, label=spec.label, kcal_share=spec.kcal_share)
            for i, spec in enumerate(specs)
        ]
        choices: list[Choice] = []
        for i, spec in enumerate(specs):
            choices += self.propose_meal(spec, i, (needs or {}).get(i, frozenset()))
        return meals, choices

    def propose_meal(
        self, spec: SlotSpec, meal_index: int, need: frozenset[str] = frozenset()
    ) -> list[Choice]:
        """끼니 하나의 자리별 후보. AI가 고른 끼니가 검사에 걸렸을 때도 이걸로 다시 채워요."""
        patterns = self.usable_patterns(spec.kind, need)
        if not patterns:
            return []
        choices: list[Choice] = []
        for role, lo, hi in self.rng.choice(patterns):
            for n in range(hi):
                cands = self.sample(role, need=need)
                if cands:
                    choices.append(Choice(meal_index=meal_index, candidates=cands, required=n < lo))
        return choices

    def boost_choices(
        self,
        meals: list[PlanMeal],
        skip: Iterable[int] = (),
        needs: SlotNeeds | None = None,
    ) -> list[Choice]:
        """단백질 보충 자리: 간식 끼니(없으면 저녁)에 단백질 보충 메뉴 후보를 하나 더 둬요.

        skip(고정한 끼니)에는 더하지 않고, 끼니 조건(needs)이 있으면 맞는 메뉴만 더해요.
        """
        cands = self.sample_tagged(PROTEIN_BOOST_TAG)
        skipped = set(skip)
        open_meals = [m for m in meals if m.slot_index not in skipped]
        snacks = [m for m in open_meals if m.label.endswith("간식")]
        dinners = [m for m in open_meals if m.label == "저녁"]
        out = []
        for m in snacks or dinners or open_meals[-1:]:
            need = (needs or {}).get(m.slot_index, frozenset())
            pool = [d for d in cands if fits(d, need)]
            if pool:
                out.append(Choice(meal_index=m.slot_index, candidates=pool, required=False))
        return out

    def sample(
        self, role: str, k: int = CANDIDATES_PER_CHOICE, need: frozenset[str] = frozenset()
    ) -> list[Dish]:
        pool = [
            d
            for d in self.by_role.get(role, [])
            if self.week_counts[d.id] < MAX_PER_WEEK and fits(d, need)
        ]
        return self._weighted_sample(pool, k)

    def sample_tagged(self, tag: str, k: int = CANDIDATES_PER_CHOICE) -> list[Dish]:
        pool = [
            d
            for ds in self.by_role.values()
            for d in ds
            if tag in d.tags and self.week_counts[d.id] < MAX_PER_WEEK
        ]
        return self._weighted_sample(pool, k)

    def _weighted_sample(self, pool: list[Dish], k: int) -> list[Dish]:
        """가중치를 둔 비복원 추출."""
        pool = list(pool)
        out: list[Dish] = []
        while pool and len(out) < k:
            weights = [self.weight(d) for d in pool]
            pick = self.rng.choices(range(len(pool)), weights=weights, k=1)[0]
            out.append(pool.pop(pick))
        return out

    def commit_day(self, meals: list[PlanMeal]) -> None:
        """최적화가 고른 메뉴를 이번 주 사용 횟수·재료에 반영해요."""
        self.commit_dishes(item.dish for meal in meals for item in meal.items)

    def commit_dishes(self, dishes: Iterable[Dish]) -> None:
        for dish in dishes:
            self.week_counts[dish.id] += 1
            self.week_foods |= shop_keys(dish)

    # ── 메뉴 하나 ────────────────────────────────────────────────────

    def weight(self, dish: Dish) -> float:
        w = 1.0
        if dish.id in self.recent:
            w *= RECENT_WEIGHT
        if self.prefer_easy:
            w *= EFFORT_WEIGHT.get(dish.effort, HARD_WEIGHT)
        keys = shop_keys(dish)
        if keys and self.week_foods:
            overlap = len(keys & self.week_foods) / len(keys)
            w *= 1 + OVERLAP_BONUS * overlap
            w *= math.exp(-NEW_FOOD_PENALTY * len(keys - self.week_foods))
        return w
