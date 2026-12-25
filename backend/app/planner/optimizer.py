"""양 맞추기: 하루 단위 정수 최적화 (OR-Tools pywraplp, SCIP).

메뉴는 모두 1인분으로 넣어요 (WHOLE_PORTIONS). 양을 0.7·1.8인분처럼 바꿔 목표를 억지로 맞추지 않고,
모자라면 메뉴를 하나 더 고르게 해요. 기본 밥만 즉석밥 한 개·큰 공기 중에서 골라요.
WHOLE_PORTIONS를 끄면 항목마다 정수 k (양 = k/10 인분, 메뉴의 portion_min~portion_max)예요.
강한 조건은 단백질 합계 ≥ 목표이고, 칼로리·탄수화물·지방은 목표와의 차이를,
1인분에서 멀어진 정도와 끼니 비율 벗어남을 벌점으로 더해 최소화해요 (명세서 "5. 양 맞추기").

한 번에 먹을 수 있는 양이 되게, 한 끼에 국물 요리(국·탕·죽·국수 등)는 하나만 넣고(강한 조건),
한 끼 무게가 MEAL_MAX_G를 넘으면 넘은 만큼 벌점을 줘요. 한 끼 안에 어색한 두 메뉴(planner/combo.py,
같은 주재료·고기 요리 두 개·탄수화물 겹침 등)를 고르면 벌점을 줘요. 하루 안 다른 끼니에 재료와
요리(조리법)가 같은 메뉴(점심 닭가슴살 구이 + 저녁 닭다리 구이, 양배추볶음 + 돼지고기
양배추볶음)를 놓아도 같은 크기의 벌점을 줘요. 같은 재료라도 요리가 다르면 괜찮아요.

규칙 선택기로 만들 때는 끼니의 자리마다 후보 메뉴 몇 개(`Choice`)를 받아,
그중 어느 메뉴를 쓸지도 같이 골라요. AI가 메뉴를 정한 식단은 양만 맞춰요.
"""

import math
from dataclasses import dataclass, field

from ortools.linear_solver import pywraplp

from app.planner.combo import (
    clash,
    day_repeat,
    day_same_family,
    feature_foods,
    is_day_main,
    protein_family,
)
from app.planner.templates import (
    BREAKFAST_LABEL,
    MAX_ITEMS_PER_MEAL,
    PLAIN_RICE_TAG,
    PROTEIN_BOOST_TAG,
    RICE_BOWL_PENALTY,
    SHARE_BAND,
)
from app.planner.types import Dish, Macros, PlanDay, PlanItem, Targets

KCAL_TOL_RATIO = 0.05
CARB_TOL_G = 10.0
# 탄수화물 허용 오차는 목표의 10%와 10g 중 큰 쪽 (2026-12-24 정함). 하루 350g이면 ±35g이에요.
CARB_TOL_RATIO = 0.10
FAT_TOL_G = 10.0
# 실제 시간이라, CPU가 0.1개인 무료 서버에서는 1초가 계산 0.1초예요. 보통 0.01초면 풀려서
# 넉넉히 둬도 느려지지 않고, 짧으면 다 풀기 전에 끊겨 답이 나빠져요 (2026-12-25).
TIME_LIMIT_MS = 3000
# 최적값과 2% 안이면 멈춰요 (허용 오차를 판단하기엔 충분해요)
MIP_GAP = 0.02
# 절단면(cut)을 만들지 않아요. 우리 문제는 작아서 절단면을 만드는 데 시간을 거의 다 썼어요:
# 실제 문제 223개를 푸는 시간이 14.7초 → 2.5초, 가장 오래 걸린 문제가 1.8초 → 0.13초였어요.
# 그 덕에 메뉴까지 고르는 풀이도 10%가 아니라 2%에서 멈춰서 답도 조금 나아졌어요 (2026-12-25).
SCIP_PARAMS = "separating/maxrounds = 0\nseparating/maxroundsroot = 0"
# 단백질 조건 때문에 풀 수 없을 때 단백질 부족에 주는 벌점 (다른 항보다 훨씬 크게)
PROTEIN_SHORT_PENALTY = 100.0
# 끼니 비율 벗어남 벌점은 허용 오차 항보다 약하게 둬요
SHARE_PENALTY = 0.5
# 한 끼 단백질은 하루 목표의 이 비율까지 (넘으면 10g마다 벌점). 아침 한 끼에 하루 단백질의
# 절반이 몰리던 문제가 있었어요 (2026-12-22 검수).
MEAL_PROTEIN_SHARE = 0.40
MEAL_PROTEIN_PENALTY = 8.0
# 아침은 하루 열량의 이 비율까지 (넘으면 칼로리 허용 오차 1만큼마다 벌점)
BREAKFAST_MAX_SHARE = 0.25
BREAKFAST_OVER_PENALTY = 2.0
# 한 끼 무게 상한(먹는 무게, app/eaten_weight.py)과 100g 넘을 때마다의 벌점.
# 벌점 1은 칼로리 허용 오차(±5%)를 다 쓰는 것과 같아요.
MEAL_MAX_G = 900.0
# MEAL_MAX_G를 그대로 쓰는 하루 열량. 이보다 많으면 비례해서 늘려요.
MEAL_MAX_BASE_KCAL = 2200.0
OVERWEIGHT_PENALTY_PER_100G = 1.0
# 한 끼 안 어색한 조합 하나당 벌점 (칼로리 허용 오차 2번 쓰는 것과 같아요)
COMBO_PENALTY = 2.0
# 하루 안 다른 끼니에 재료와 요리(조리법)가 같은 메뉴 하나당 벌점
DAY_REPEAT_PENALTY = 3.0
# 주재료만 같고 요리는 다른 메뉴(점심 가지조림 + 저녁 가지나물)는 이 비율만큼만 벌점
DAY_SHARE_WEIGHT = 0.4
# 점심·저녁 한 끼에 채소가 적어도 이만큼(반찬 한 접시쯤). 모자라면 벌점이에요: 하나도 없으면
# VEG_SHORT_PENALTY. 밥 + 고기뿐인 끼니가 30%였어요 (2026-12-24 점검)
VEG_MEAL_MIN_G = 70.0
VEG_SHORT_PENALTY = 5.0
VEG_SHORT_PENALTY_HARD = 1.0
# 하루 나트륨(WHO 권고 2000mg)을 고칠 수 있는 끼니의 열량 비율만큼 나눠, 넘으면 1000mg마다 벌점
SODIUM_DAY_MG = 2000.0
SODIUM_PENALTY_PER_1000MG = 1.5
# 한 끼 메뉴(밥 빼고)가 PlanMeal.max_dishes를 넘은 하나마다 벌점. 1인 가구 한 끼에 반찬이
# 네 가지까지 붙었어요 (2026-12-25)
MANY_DISHES_PENALTY = 3.0
MANY_DISHES_PENALTY_HARD = 1.0
# AI가 고른 메뉴를 그대로 두면 받는 점수 (목표 때문에 꼭 필요한 만큼만 바꾸게)
KEEP_BONUS = 2.0
# 메뉴는 1인분으로만 (기본 밥은 즉석밥 크기 중에서)
WHOLE_PORTIONS = True
# 한 끼에 절대 같이 놓지 않는 조합: 나라 섞기, 같은 주재료(닭가슴살 구이 + 닭가슴살 스크램블).
# 강한 조건으로 풀고, 그래서 풀 수 없을 때만 벌점으로 바꿔 다시 풀어요.
HARD_CLASHES = frozenset({"mixed_cuisine", "same_food", "two_meat_fish"})


@dataclass
class Choice:
    """끼니의 한 자리: 후보 중 하나를 고르거나(required면 꼭), 비워 둬요."""

    meal_index: int
    candidates: list[Dish]
    required: bool = True
    # 메뉴 id → 고르면 더하는 벌점 (이번 식단에 새 주재료를 들이는 메뉴 등, 규칙 선택기가 매겨요)
    costs: dict[int, float] = field(default_factory=dict)
    # AI가 고른 메뉴의 id. 이 메뉴를 빼거나 바꾸면 KEEP_BONUS만큼 손해예요. soft=False에서도 지켜요.
    keep: int | None = None


@dataclass
class SolveResult:
    solved: bool
    objective: float
    protein_hard: bool
    # 끼니에 이미 있던, 고정 안 된 항목의 양 (끼니·항목 순서)
    portions: list[float] = field(default_factory=list)
    # 새로 고른 메뉴: (끼니 번호, 메뉴, 양)
    chosen: list[tuple[int, Dish, float]] = field(default_factory=list)


def carb_tol(targets: Targets) -> float:
    return max(CARB_TOL_G, CARB_TOL_RATIO * targets.carb)


def within_tolerance(totals: Macros, targets: Targets) -> bool:
    """칼로리 ±5%, 탄수화물 ±10%(최소 10g), 지방 ±10g, 단백질은 목표 이상."""
    return (
        abs(totals.kcal - targets.kcal) <= KCAL_TOL_RATIO * targets.kcal + 1e-6
        and abs(totals.carb - targets.carb) <= carb_tol(targets) + 1e-6
        and abs(totals.fat - targets.fat) <= FAT_TOL_G + 1e-6
        and totals.protein >= targets.protein - 1e-6
    )


def target_miss(totals: Macros, targets: Targets) -> float:
    """칼로리·탄수화물·지방이 허용 오차를 넘은 만큼의 합 (허용 오차 하나 = 1)."""
    return (
        max(0.0, abs(totals.kcal - targets.kcal) / max(KCAL_TOL_RATIO * targets.kcal, 1.0) - 1)
        + max(0.0, abs(totals.carb - targets.carb) / carb_tol(targets) - 1)
        + max(0.0, abs(totals.fat - targets.fat) / FAT_TOL_G - 1)
    )


def solve_day(
    day: PlanDay,
    choices: list[Choice] | None = None,
    time_limit_ms: int = TIME_LIMIT_MS,
    soft: bool = True,
    need_protein: bool = False,
) -> SolveResult:
    """고정되지 않은 항목의 양을 맞추고, choices가 있으면 그 자리의 메뉴도 골라 끼니에 넣어요.

    결과는 day에 바로 써요. 단백질 조건 때문에 풀 수 없으면 단백질을 벌점으로 바꿔 다시 풀고,
    그래도 안 되면 꼭 넣을 자리를 선택으로 바꿔 한 번 더 풀어요. need_protein이면 단백질을 못
    맞출 때 다시 풀지 않고 바로 solved=False로 돌려줘요 (더 나은 후보로 또 풀 기회가 있을 때).
    """
    choices = choices or []
    # soft: 고르는 취향(새 주재료 벌점, 한 끼 단백질·아침 열량 상한)도 목표에 넣어요.
    # 취향 때문에 허용 오차를 벗어나면 부르는 쪽(week.solve_day_with_boost)이 soft=False로
    # 다시 풀어요.
    if need_protein:
        result = _solve_hard(day, choices, time_limit_ms, strict=True, soft=soft)
    else:
        result = _solve_all(day, choices, time_limit_ms, soft=soft)
    if result.solved:
        free_items = [item for meal in day.meals for item in meal.items if not item.fixed]
        for item, portion in zip(free_items, result.portions, strict=True):
            item.portion = portion
        for meal_index, dish, portion in result.chosen:
            day.meals[meal_index].items.append(PlanItem(dish=dish, portion=portion))
    day.within_tolerance = within_tolerance(day.macros, day.targets)
    return result


def _protein_reach(day: PlanDay, choices: list[Choice]) -> float:
    """이 후보들로 채울 수 있는 단백질의 최댓값 (끼니당 메뉴 수만 지켜요. 실제로는 더 적어요)."""
    total = 0.0
    for m_idx, meal in enumerate(day.meals):
        total += sum(
            i.dish.per_serving.protein * (i.portion if i.fixed else _max_portion(i.dish))
            for i in meal.items
        )
        best = sorted(
            (
                max(d.per_serving.protein * _max_portion(d) for d in c.candidates)
                for c in choices
                if c.meal_index == m_idx and c.candidates
            ),
            reverse=True,
        )
        total += sum(best[: max(0, MAX_ITEMS_PER_MEAL - len(meal.items))])
    return total


def _max_portion(dish: Dish) -> float:
    return max(dish.portion_choices) if dish.portion_choices else _bounds(dish)[1] / 10


def _solve_hard(
    day: PlanDay, choices: list[Choice], time_limit_ms: int, strict: bool, soft: bool
) -> SolveResult:
    """단백질이 강한 조건인 풀이. 단백질이 모자랄 게 뻔하면 풀지 않아요 (못 푸는 문제의 1/4쯤)."""
    if _protein_reach(day, choices) < day.targets.protein - 1e-6:
        return SolveResult(solved=False, objective=math.inf, protein_hard=True)
    return _solve(day, choices, True, time_limit_ms, strict=strict, soft=soft)


def _solve_all(day: PlanDay, choices: list[Choice], time_limit_ms: int, soft: bool) -> SolveResult:
    result = SolveResult(solved=False, objective=math.inf, protein_hard=True)
    for strict in (True, False):
        result = _solve_hard(day, choices, time_limit_ms, strict=strict, soft=soft)
        if not result.solved:
            result = _solve(day, choices, False, time_limit_ms, strict=strict, soft=soft)
        if result.solved:
            break
    if not result.solved and any(c.required for c in choices):
        # 꼭 넣을 자리끼리 후보가 겹쳐 풀 수 없을 때 (예: 이번 주에 남은 밥 메뉴가 하나뿐인데
        # 두 끼니가 모두 밥을 원함): 자리를 선택으로 바꿔 하루가 통째로 비지 않게 해요.
        loose = [Choice(c.meal_index, c.candidates, False, c.costs, c.keep) for c in choices]
        result = _solve(day, loose, protein_hard=False, time_limit_ms=time_limit_ms, soft=soft)
    return result


class _Portion:
    """항목 하나의 양: 식에 쓰는 양(of)과 풀고 난 뒤의 양(value). y는 고를 자리에서 고르면 1."""

    def __init__(self, solver, dish: Dish, y=None):
        self.y = 1.0 if y is None else y
        self.bigger = None
        self.dev = None  # 1인분에서 멀어진 정도 (k 단위: 양 × 10)
        sizes = dish.portion_choices
        if WHOLE_PORTIONS and PLAIN_RICE_TAG not in dish.tags:
            # 언제나 1인분 (마리로 사는 메뉴 등은 1인분에 가장 가까운 크기 하나만).
            # 크기가 하나면 양을 정하는 변수를 따로 만들지 않아요 (식이 작아져 빨라요)
            sizes = (min(sizes, key=lambda c: abs(c - 1.0)) if sizes else 1.0,)
        self.sizes = sizes
        self.k = None
        if len(sizes) == 1:
            if abs(sizes[0] - 1.0) > 1e-9:
                self.dev = self.y * (abs(sizes[0] - 1.0) * 10)
            return
        if sizes:
            # 정해진 크기 중 하나 (고를 자리면 y가 1일 때만 하나)
            self.bs = [solver.BoolVar("") for _ in sizes]
            solver.Add(solver.Sum(self.bs) == self.y)
            self.k = solver.Sum([b * (c * 10) for b, c in zip(self.bs, sizes, strict=True)])
            # 즉석밥은 큰 공기·두 개에 벌점을 줘서, 반찬 양으로 맞출 수 있으면 한 개로 해요
            if PLAIN_RICE_TAG in dish.tags and len(self.bs) == len(RICE_BOWL_PENALTY):
                self.bigger = solver.Sum(
                    [b * p for b, p in zip(self.bs, RICE_BOWL_PENALTY, strict=True)]
                )
        else:
            lo, hi = _bounds(dish)
            self.k = solver.IntVar(lo if y is None else 0, hi, "")
            if y is not None:
                solver.Add(self.k >= lo * y)
                solver.Add(self.k <= hi * y)
        self.dev = solver.NumVar(0, solver.infinity(), "")
        solver.Add(self.dev >= self.k - 10 * self.y)
        solver.Add(self.dev >= 10 * self.y - self.k)

    def of(self, per_serving: float):
        """1인분에 per_serving만큼 든 것의 양."""
        if self.k is None:
            return self.y * (self.sizes[0] * per_serving)
        return self.k * (per_serving / 10)

    def value(self) -> float:
        if self.k is None:
            return self.sizes[0]
        if self.sizes:
            for b, c in zip(self.bs, self.sizes, strict=True):
                if b.solution_value() > 0.5:
                    return c
            return 0.0
        return round(self.k.solution_value()) / 10


def _bounds(dish: Dish) -> tuple[int, int]:
    if WHOLE_PORTIONS:
        return 10, 10
    lo = math.ceil(dish.portion_min * 10 - 1e-9)
    hi = math.floor(dish.portion_max * 10 + 1e-9)
    return lo, max(lo, hi)


def _solve(
    day: PlanDay,
    choices: list[Choice],
    protein_hard: bool,
    time_limit_ms: int,
    strict: bool = False,
    soft: bool = False,
) -> SolveResult:
    t = day.targets
    # 한 끼 무게 상한은 하루 열량에 맞춰 늘려요 (많이 먹는 사람은 한 끼가 더 무거워요)
    meal_max_g = MEAL_MAX_G * max(1.0, t.kcal / MEAL_MAX_BASE_KCAL)
    solver = pywraplp.Solver.CreateSolver("SCIP")
    if solver is None:  # pragma: no cover - ortools 설치 문제
        raise RuntimeError("SCIP 솔버를 만들 수 없어요")
    solver.SetTimeLimit(time_limit_ms)
    solver.SetSolverSpecificParametersAsString(SCIP_PARAMS)
    inf = solver.infinity()

    n_meals = len(day.meals)
    meal_const = [0.0] * n_meals
    meal_terms: list[list] = [[] for _ in range(n_meals)]
    meal_p_const = [0.0] * n_meals
    meal_p_terms: list[list] = [[] for _ in range(n_meals)]
    meal_counts: list[list] = [[] for _ in range(n_meals)]
    meal_grams_const = [0.0] * n_meals
    meal_grams: list[list] = [[] for _ in range(n_meals)]
    meal_veg_const = [0.0] * n_meals
    meal_veg: list[list] = [[] for _ in range(n_meals)]
    sodium_terms: list = []
    meal_liquid_const = [0] * n_meals
    meal_liquid: list[list] = [[] for _ in range(n_meals)]
    const = Macros()
    p_terms, c_terms, f_terms, dev_terms = [], [], [], []
    existing_free: list[_Portion] = []
    bigger_terms: list = []
    used_by_dish: dict[int, list] = {}
    fixed_dish_ids: set[int] = set()
    meal_present: list[list[Dish]] = [[] for _ in range(n_meals)]

    # 1) 이미 끼니에 있는 항목
    for m_idx, meal in enumerate(day.meals):
        for item in meal.items:
            n = item.dish.per_serving
            fixed_dish_ids.add(item.dish.id)
            meal_present[m_idx].append(item.dish)
            meal_liquid_const[m_idx] += item.dish.liquid
            if item.fixed:
                meal_veg_const[m_idx] += item.dish.veg_g * item.portion
                const = const + n.scaled(item.portion)
                meal_const[m_idx] += n.kcal * item.portion
                meal_p_const[m_idx] += n.protein * item.portion
                meal_grams_const[m_idx] += (item.dish.serving_g or 0.0) * item.portion
                meal_counts[m_idx].append(1)
                continue
            portion = _Portion(solver, item.dish)
            if portion.bigger is not None:
                bigger_terms.append(portion.bigger)
            if portion.dev is not None:
                dev_terms.append(portion.dev)
            existing_free.append(portion)
            if item.dish.serving_g:
                meal_grams[m_idx].append(portion.of(item.dish.serving_g))
            _add_nutrition(portion, n, meal_terms[m_idx], p_terms, c_terms, f_terms)
            meal_p_terms[m_idx].append(portion.of(n.protein))
            meal_veg[m_idx].append(portion.of(item.dish.veg_g))
            sodium_terms.append(portion.of(item.dish.sodium_mg))
            meal_counts[m_idx].append(1)

    # 2) 고를 자리
    picks: list[tuple[int, Dish, pywraplp.Variable, _Portion]] = []
    pick_choice: list[int] = []  # picks마다 몇 번째 자리인지
    pick_costs: list = []
    for choice_no, choice in enumerate(choices):
        ys = []
        for dish in choice.candidates:
            if dish.id in fixed_dish_ids:
                continue
            y = solver.BoolVar("")
            portion = _Portion(solver, dish, y)
            if portion.bigger is not None:
                bigger_terms.append(portion.bigger)
            if portion.dev is not None:
                dev_terms.append(portion.dev)
            m_idx = choice.meal_index
            _add_nutrition(portion, dish.per_serving, meal_terms[m_idx], p_terms, c_terms, f_terms)
            meal_p_terms[m_idx].append(portion.of(dish.per_serving.protein))
            if dish.veg_g:
                meal_veg[m_idx].append(portion.of(dish.veg_g))
            if dish.sodium_mg:
                sodium_terms.append(portion.of(dish.sodium_mg))
            ys.append(y)
            meal_counts[choice.meal_index].append(y)
            if dish.serving_g:
                meal_grams[choice.meal_index].append(portion.of(dish.serving_g))
            if dish.liquid:
                meal_liquid[choice.meal_index].append(y)
            if PLAIN_RICE_TAG not in dish.tags:  # 기본 밥은 하루 여러 끼니에 같은 밥을 써요
                used_by_dish.setdefault(dish.id, []).append(y)
            picks.append((choice.meal_index, dish, y, portion))
            pick_choice.append(choice_no)
            if soft and (cost := choice.costs.get(dish.id)):
                pick_costs.append(y * cost)
            if dish.id == choice.keep:
                pick_costs.append(y * -KEEP_BONUS)
        if ys:
            if choice.required:
                solver.Add(solver.Sum(ys) == 1)
            else:
                solver.Add(solver.Sum(ys) <= 1)
    # 같은 날 같은 메뉴는 한 번만 (기본 밥 빼고), 끼니당 메뉴는 4개까지
    for ys in used_by_dish.values():
        if len(ys) > 1:
            solver.Add(solver.Sum(ys) <= 1)
    for counts in meal_counts:
        if any(not isinstance(c, int) for c in counts):
            solver.Add(solver.Sum(counts) <= MAX_ITEMS_PER_MEAL)
    many_terms = []
    for m_idx, meal in enumerate(day.meals):
        ys = [y for mi, d, y, _ in picks if mi == m_idx and PLAIN_RICE_TAG not in d.tags]
        have = sum(PLAIN_RICE_TAG not in d.tags for d in meal_present[m_idx])
        if len(ys) + have > meal.max_dishes:
            many = solver.NumVar(0, inf, "")
            solver.Add(many >= solver.Sum(ys) + have - meal.max_dishes)
            many_terms.append(many)
    # 주반찬을 고른 끼니는 밥도 (밥을 고를 수 있는 끼니만, 단백질 보충 메뉴는 빼고).
    # 아침 열량 상한 때문에 아침에 밥 없이 주반찬만 남는 일이 있었어요.
    for m_idx in range(n_meals):
        if any(d.slot_role in ("staple", "one_dish") for d in meal_present[m_idx]):
            continue
        rice_ys = [y for mi, d, y, _ in picks if mi == m_idx and PLAIN_RICE_TAG in d.tags]
        if not rice_ys:
            continue
        for mi, d, y, _ in picks:
            if mi == m_idx and d.slot_role == "main" and PROTEIN_BOOST_TAG not in d.tags:
                solver.Add(y <= solver.Sum(rice_ys))
    # 국물 요리는 한 끼에 하나만 (이미 넣은 것 포함)
    for m_idx, liquid in enumerate(meal_liquid):
        if liquid:
            solver.Add(solver.Sum(liquid) <= max(0, 1 - meal_liquid_const[m_idx]))

    combo_terms = _combo_terms(solver, picks, meal_present, strict)
    snack = [_is_snack(m.label) for m in day.meals]
    day_terms = _day_terms(solver, picks, pick_choice, meal_present, snack, strict and soft)

    k_tot = const.kcal + solver.Sum([x for terms in meal_terms for x in terms])
    p_tot = const.protein + solver.Sum(p_terms)
    c_tot = const.carb + solver.Sum(c_terms)
    f_tot = const.fat + solver.Sum(f_terms)

    dk_p, dk_m = solver.NumVar(0, inf, ""), solver.NumVar(0, inf, "")
    dc_p, dc_m = solver.NumVar(0, inf, ""), solver.NumVar(0, inf, "")
    df_p, df_m = solver.NumVar(0, inf, ""), solver.NumVar(0, inf, "")
    solver.Add(k_tot - t.kcal == dk_p - dk_m)
    solver.Add(c_tot - t.carb == dc_p - dc_m)
    solver.Add(f_tot - t.fat == df_p - df_m)

    kcal_tol = max(KCAL_TOL_RATIO * t.kcal, 1.0)
    objective = [
        (dk_p + dk_m) * (1 / kcal_tol),
        (dc_p + dc_m) * (1 / carb_tol(t)),
        (df_p + df_m) * (1 / FAT_TOL_G),
        solver.Sum(dev_terms) * (0.2 / 10),
        *pick_costs,
    ]
    if protein_hard:
        solver.Add(p_tot >= t.protein)
        objective.append((p_tot - t.protein) * (0.5 / 10))
    else:
        dp_p, dp_m = solver.NumVar(0, inf, ""), solver.NumVar(0, inf, "")
        solver.Add(p_tot - t.protein == dp_p - dp_m)
        objective.append(dp_m * (PROTEIN_SHORT_PENALTY / 10))
        objective.append(dp_p * (0.5 / 10))
    # 끼니 비율이 ±10%p를 벗어난 만큼 벌점
    for m_idx, meal in enumerate(day.meals):
        if not meal_terms[m_idx]:
            continue  # 바꿀 수 없는 끼니(먹은 끼니 등)는 비율을 따지지 않아요
        e = solver.NumVar(0, inf, "")
        meal_kcal = meal_const[m_idx] + solver.Sum(meal_terms[m_idx])
        solver.Add(meal_kcal <= (meal.kcal_share + SHARE_BAND) * t.kcal + e)
        solver.Add(meal_kcal >= (meal.kcal_share - SHARE_BAND) * t.kcal - e)
        objective.append(e * (SHARE_PENALTY / kcal_tol))
    # 한 끼 단백질이 하루 목표의 MEAL_PROTEIN_SHARE를 넘은 만큼 벌점 (끼니마다 고르게).
    # 고칠 수 있는 끼니가 세 끼 이상일 때만: 하루 두 끼면 한 끼에 절반은 먹어야 해요.
    # 먹은 끼니(바꿀 수 없는 끼니)가 있으면 남은 단백질을 남은 끼니 열량 비율대로 나눠 봐요.
    open_idx = [i for i in range(n_meals) if meal_p_terms[i]]
    if soft and len(open_idx) >= 3:
        open_share = sum(day.meals[i].kcal_share for i in open_idx) or 1.0
        left_p = max(
            0.0, t.protein - sum(meal_p_const[i] for i in range(n_meals) if i not in open_idx)
        )
        for m_idx in open_idx:
            over = solver.NumVar(0, inf, "")
            meal_p = meal_p_const[m_idx] + solver.Sum(meal_p_terms[m_idx])
            share = day.meals[m_idx].kcal_share / open_share
            solver.Add(over >= meal_p - max(MEAL_PROTEIN_SHARE * t.protein, left_p * share))
            objective.append(over * (MEAL_PROTEIN_PENALTY / 10))
    # 아침이 하루 열량의 BREAKFAST_MAX_SHARE를 넘은 만큼 더 큰 벌점 (아침은 가볍게)
    for m_idx, meal in enumerate(day.meals):
        if not soft or meal.label != BREAKFAST_LABEL or not meal_terms[m_idx]:
            continue
        over = solver.NumVar(0, inf, "")
        meal_kcal = meal_const[m_idx] + solver.Sum(meal_terms[m_idx])
        solver.Add(over >= meal_kcal - BREAKFAST_MAX_SHARE * t.kcal)
        objective.append(over * (BREAKFAST_OVER_PENALTY / kcal_tol))
    # 점심·저녁마다 채소가 VEG_MEAL_MIN_G보다 모자란 만큼 벌점. 목표가 먼저인 풀이(soft=False)에도
    # 작게 남겨서, 목표를 비슷하게 맞추는 답끼리는 채소가 있는 쪽을 골라요 (2026-12-25)
    veg_penalty = VEG_SHORT_PENALTY if soft else VEG_SHORT_PENALTY_HARD
    for m_idx, meal in enumerate(day.meals):
        if not meal_veg[m_idx] or meal.label == BREAKFAST_LABEL or _is_snack(meal.label):
            continue
        short = solver.NumVar(0, inf, "")
        veg = meal_veg_const[m_idx] + solver.Sum(meal_veg[m_idx])
        solver.Add(short >= VEG_MEAL_MIN_G - veg)
        objective.append(short * (veg_penalty / VEG_MEAL_MIN_G))
    # 고칠 수 있는 끼니의 나트륨이 제 몫을 넘은 만큼 벌점
    if soft and sodium_terms:
        over = solver.NumVar(0, inf, "")
        limit = SODIUM_DAY_MG * sum(day.meals[i].kcal_share for i in open_idx)
        solver.Add(over >= solver.Sum(sodium_terms) - limit)
        objective.append(over * (SODIUM_PENALTY_PER_1000MG / 1000))
    # 한 끼 무게가 상한을 넘은 만큼 벌점
    for m_idx in range(n_meals):
        if not meal_grams[m_idx]:
            continue
        over = solver.NumVar(0, inf, "")
        solver.Add(over >= meal_grams_const[m_idx] + solver.Sum(meal_grams[m_idx]) - meal_max_g)
        objective.append(over * (OVERWEIGHT_PENALTY_PER_100G / 100))

    if many_terms:
        many_cost = MANY_DISHES_PENALTY if soft else MANY_DISHES_PENALTY_HARD
        objective.append(solver.Sum(many_terms) * many_cost)
    if combo_terms:
        objective.append(solver.Sum(combo_terms) * COMBO_PENALTY)
    if day_terms:
        objective.append(solver.Sum(day_terms) * DAY_REPEAT_PENALTY)
    if bigger_terms:
        objective.append(solver.Sum(bigger_terms))

    solver.Minimize(solver.Sum(objective))
    params = pywraplp.MPSolverParameters()
    params.SetDoubleParam(params.RELATIVE_MIP_GAP, MIP_GAP)
    status = solver.Solve(params)
    if status not in (pywraplp.Solver.OPTIMAL, pywraplp.Solver.FEASIBLE):
        return SolveResult(solved=False, objective=math.inf, protein_hard=protein_hard)

    return SolveResult(
        solved=True,
        objective=solver.Objective().Value(),
        protein_hard=protein_hard,
        portions=[p.value() for p in existing_free],
        chosen=[
            (meal_index, dish, p.value())
            for meal_index, dish, y, p in picks
            if y.solution_value() > 0.5
        ],
    )


def _combo_terms(solver, picks, meal_present: list[list[Dish]], strict: bool = False) -> list:
    """어색한 조합마다 1이 되는 항: 고를 메뉴와 이미 있는 메뉴, 고를 메뉴 두 개.

    strict면 HARD_CLASHES 조합은 벌점 대신 아예 못 고르게 해요.
    """
    terms = []
    by_meal: dict[int, list[tuple[Dish, pywraplp.Variable]]] = {}
    for meal_index, dish, y, _ in picks:
        for present in meal_present[meal_index]:
            why = clash(dish, present)
            if strict and why in HARD_CLASHES:
                solver.Add(y == 0)
            elif why:
                terms.extend([y] * _clash_weight(why))
        for other, y2 in by_meal.get(meal_index, []):
            why = clash(dish, other) if other.id != dish.id else None
            if strict and why in HARD_CLASHES:
                solver.Add(y + y2 <= 1)
            elif why:
                z = solver.NumVar(0, 1, "")
                solver.Add(z >= y + y2 - 1)
                terms.extend([z] * _clash_weight(why))
        by_meal.setdefault(meal_index, []).append((dish, y))
    return terms


def _clash_weight(why: str) -> int:
    """목표가 먼저인 풀이(strict=False)에서도 강한 조건이던 조합은 세 배로 피해요."""
    return 3 if why in HARD_CLASHES else 1


def _is_snack(label: str) -> bool:
    return label.endswith("간식")


def _day_terms(
    solver,
    picks,
    pick_choice: list[int],
    meal_present: list[list[Dish]],
    snack: list[bool],
    strict: bool = False,
) -> list:
    """하루 안 다른 두 끼니(간식 빼고)에 재료와 요리가 같은 메뉴가 놓이면 1이 되는 항.

    strict면 같은 날 주메뉴의 단백질 재료가 겹치는 것(점심 돼지 + 저녁 돼지)은 아예 못 고르게 해요.
    """
    terms = []
    seen: list[tuple[int, Dish, pywraplp.Variable]] = []
    for meal_index, dish, y, _ in picks:
        if snack[meal_index]:
            continue
        for other_meal, present in enumerate(meal_present):
            if other_meal == meal_index or snack[other_meal]:
                continue
            if any(day_repeat(dish, p) for p in present):
                terms.append(y)
        for other_meal, other, y2 in seen:
            if other_meal == meal_index or not day_repeat(dish, other):
                continue
            if strict and day_same_family(dish, other):
                continue  # 아래에서 단백질 재료마다 묶어서 막아요
            z = solver.NumVar(0, 1, "")
            solver.Add(z >= y + y2 - 1)
            terms.append(z)
        seen.append((meal_index, dish, y))
    if strict:
        for used in _uses_by_meal(solver, picks, pick_choice, snack, _day_family).values():
            if len(used) > 1:
                solver.Add(solver.Sum(list(used.values())) <= 1)
    foods = _uses_by_meal(solver, picks, pick_choice, snack, feature_foods)
    for food, used in foods.items():
        there = [
            m
            for m, present in enumerate(meal_present)
            if not snack[m] and any(food in feature_foods(d) for d in present)
        ]
        terms_of = [u for m, u in used.items() if m not in there]
        if terms_of and len(terms_of) + len(there) > 1:
            v = solver.NumVar(0, solver.infinity(), "")
            solver.Add(v >= solver.Sum(terms_of) + len(there) - 1)
            terms.append(v * DAY_SHARE_WEIGHT)
    return terms


def _day_family(dish: Dish) -> set[str]:
    """주메뉴의 단백질 재료 (day_same_family와 같은 기준)."""
    family = protein_family(dish) if is_day_main(dish) else None
    return {family} if family else set()


def _uses_by_meal(solver, picks, pick_choice: list[int], snack: list[bool], keys_of) -> dict:
    """열쇠(주재료·단백질 재료) → 끼니 → 그 끼니에서 고르면 1이 되는 변수 (간식은 빼요).

    메뉴를 두 개씩 짝지으면 식이 많고 느슨해서 풀이가 느려요. 한 자리에서는 하나만 고르니,
    같은 자리의 후보는 더해서 한 줄로 써요.
    """
    groups: dict[str, dict[int, dict[int, list]]] = {}
    for (meal_index, dish, y, _), choice_no in zip(picks, pick_choice, strict=True):
        if snack[meal_index]:
            continue
        for key in keys_of(dish):
            by_meal = groups.setdefault(key, {})
            by_meal.setdefault(meal_index, {}).setdefault(choice_no, []).append(y)
    out: dict = {}
    for key, by_meal in groups.items():
        for meal_index, by_choice in by_meal.items():
            u = solver.NumVar(0, 1, "")
            for ys in by_choice.values():
                solver.Add(u >= solver.Sum(ys))
            out.setdefault(key, {})[meal_index] = u
    return out


def _add_nutrition(portion: _Portion, n: Macros, kcal_terms, p_terms, c_terms, f_terms) -> None:
    kcal_terms.append(portion.of(n.kcal))
    p_terms.append(portion.of(n.protein))
    c_terms.append(portion.of(n.carb))
    f_terms.append(portion.of(n.fat))
