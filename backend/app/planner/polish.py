"""다 짠 하루 다듬기: 메뉴 한두 개를 바꿔 끼워 흠(planner/quality.py)을 고쳐요.

하루를 통째로 다시 뽑으면 목표를 맞추는 답이 넷에 하나꼴이라, 흠이 있어도 견줄 답이 없었어요.
또 단백질 목표가 빠듯하면 멸치볶음 하나를 채소로 바꾸는 것만으로 목표가 깨져서, 주반찬을 단백질이
더 많은 걸로 같이 바꿔야 했어요 (2026-12-25). 메뉴는 1인분 고정이라 더하기만 하면 영양이 나와서,
풀이기 없이 후보를 하나하나 셈해요 (두 자리를 같이 바꿔도 0.1초쯤).
"""

from collections.abc import Callable
from dataclasses import replace
from itertools import combinations, product
from math import prod

from app.planner.combo import clash
from app.planner.optimizer import (
    MEAL_MAX_BASE_KCAL,
    MEAL_MAX_G,
    SODIUM_DAY_MG,
    within_tolerance,
)
from app.planner.rule_picker import RulePicker
from app.planner.templates import PLAIN_RICE_TAG, PROTEIN_BOOST_TAG
from app.planner.types import Dish, Macros, PlanDay, PlanItem, PlanMeal, SlotNeeds

# 고치는 횟수. 한 번에 한두 자리씩 바꿔요
ROUNDS = 2
# 흠 점수가 가장 좋은 답과 이만큼 안에서는 비슷하게 좋은 답으로 쳐요 (새 재료 하나 = 0.15)
NEAR = 0.3
# 끼니 열량이 제 몫에서 이만큼 넘게 벗어나는 바꿈은 안 해요 (이미 그랬으면 더 나빠지지만 않게)
MEAL_SHARE_OFF = 0.3
# 흠을 셈해 볼 답의 수 (목표를 맞춘 답이 아주 많을 때)
MAX_SCORED = 400

Score = Callable[[PlanDay, float], tuple]


def polish_day(
    picker: RulePicker, day: PlanDay, objective: float, needs: SlotNeeds | None, score: Score
) -> tuple[tuple, PlanDay]:
    """더 나은 하루가 있으면 그 하루, 없으면 그대로. 고정한 끼니와 간식은 건드리지 않아요."""
    key = score(day, objective)
    for _round in range(ROUNDS):
        if day.within_tolerance and not day.flaws:
            break
        slots = _slots(picker, day, needs)
        better: list[tuple[tuple, PlanDay]] = []
        for n in (1, 2):
            tries = ((score(new, _cost(picker, new)), new) for new in _swaps(day, slots, n))
            better += [(k, new) for k, new in tries if k[:4] < key[:4]]
            if any(not new.flaws for _, new in better):
                break
        if not better:
            break
        # 가장 좋은 답만 고르면 단백질이 가장 많은 반찬(멸치볶음)으로 쏠려요. 비슷하게 좋은 답 중
        # 자주 고를 만한 메뉴(입맛, 최근 먹은 것)를 따져 뽑아요
        top = min(k for k, _ in better)
        near = [x for x in better if x[0][:3] == top[:3] and x[0][3] <= top[3] + NEAR]
        weights = [_weight(picker, day, new) for _, new in near]
        key, day = picker.rng.choices(near, weights=weights, k=1)[0]
    return key, day


def _weight(picker: RulePicker, old: PlanDay, new: PlanDay) -> float:
    """새로 들어온 메뉴를 규칙 선택기가 고를 가중치 (두 개면 곱해요)."""
    had = {i.dish.id for m in old.meals for i in m.items}
    put = [i.dish for m in new.meals for i in m.items if i.dish.id not in had]
    return max(prod(picker.weight(d) for d in put), 1e-9)


def _slots(picker: RulePicker, day: PlanDay, needs: SlotNeeds | None):
    """바꿔 볼 자리: (끼니 번호, 메뉴 번호, 후보들). None은 자리를 비우는 것 (반찬만)."""
    today = [i.dish for m in day.meals for i in m.items]
    out = []
    for mi, meal in enumerate(day.meals):
        if any(i.fixed for i in meal.items) or meal.label.endswith("간식"):
            continue
        need = (needs or {}).get(meal.slot_index, frozenset())
        for ii, item in enumerate(meal.items):
            dish = item.dish
            if PLAIN_RICE_TAG in dish.tags:
                continue
            others = [i.dish for k, i in enumerate(meal.items) if k != ii]
            cands: list[Dish | None] = [
                d
                for d in picker.swap_candidates(dish, meal, need, today)
                if not any(clash(d, o) for o in others)
                and d.liquid + sum(o.liquid for o in others) <= 1
            ]
            left = [o for o in others if PLAIN_RICE_TAG not in o.tags]
            if left and (dish.slot_role == "side" or PROTEIN_BOOST_TAG in dish.tags):
                cands.append(None)
            if cands:
                out.append((mi, ii, cands))
    return out


def _swaps(day: PlanDay, slots, n: int):
    """n자리를 바꿔 목표를 맞추는 하루들. 밥 크기는 목표에 맞게 다시 골라요."""
    t = day.targets
    meal_max_g = MEAL_MAX_G * max(1.0, t.kcal / MEAL_MAX_BASE_KCAL)
    rice = [
        (mi, ii, i.dish)
        for mi, m in enumerate(day.meals)
        for ii, i in enumerate(m.items)
        if not i.fixed and PLAIN_RICE_TAG in i.dish.tags and i.dish.portion_choices
    ]
    # 밥 크기 조합 (지금 크기와 가까운 것부터)
    sizes = sorted(
        product(*(d.portion_choices for _, _, d in rice)),
        key=lambda ps: sum(
            abs(p - day.meals[mi].items[ii].portion)
            for p, (mi, ii, _) in zip(ps, rice, strict=True)
        ),
    )
    rices = [
        (ps, _total(d.per_serving.scaled(p) for p, (_, _, d) in zip(ps, rice, strict=True)))
        for ps in sizes
    ]
    rice_at = {(mi, ii) for mi, ii, _ in rice}
    made = 0
    for chosen in combinations(slots, n):
        out_at = {(mi, ii) for mi, ii, _ in chosen}
        base = _total(
            i.dish.per_serving.scaled(i.portion)
            for mi, m in enumerate(day.meals)
            for ii, i in enumerate(m.items)
            if (mi, ii) not in out_at and (mi, ii) not in rice_at
        )
        for dishes in product(*(c for _, _, c in chosen)):
            real = [d for d in dishes if d is not None]
            if n == 2 and (not real or not _pair_ok(chosen, dishes)):
                continue
            total = _total([base, *(d.per_serving.scaled(one_portion(d)) for d in real)])
            for ps, r in rices:
                if not within_tolerance(total + r, t):
                    continue
                new = _build(day, chosen, dishes, rice, ps)
                if _meals_ok(day, new, meal_max_g):
                    yield new
                    made += 1
                    break
            if made >= MAX_SCORED:
                return


def _pair_ok(chosen, dishes) -> bool:
    (m1, _, _), (m2, _, _) = chosen
    a, b = dishes
    if a is None or b is None:
        return True
    return a.id != b.id and (m1 != m2 or (not clash(a, b) and a.liquid + b.liquid <= 1))


def one_portion(dish: Dish) -> float:
    """메뉴는 1인분 (마리로 사는 메뉴 등은 1인분에 가장 가까운 크기, 최적화와 같아요)."""
    return min(dish.portion_choices or (1.0,), key=lambda c: abs(c - 1.0))


def _build(day: PlanDay, chosen, dishes, rice, sizes) -> PlanDay:
    put = {(mi, ii): d for (mi, ii, _), d in zip(chosen, dishes, strict=True)}
    size = {(mi, ii): p for (mi, ii, _), p in zip(rice, sizes, strict=True)}
    meals: list[PlanMeal] = []
    for mi, meal in enumerate(day.meals):
        items = []
        for ii, item in enumerate(meal.items):
            if (mi, ii) in put:
                if (dish := put[(mi, ii)]) is not None:
                    items.append(PlanItem(dish=dish, portion=one_portion(dish)))
            elif (mi, ii) in size:
                items.append(PlanItem(dish=item.dish, portion=size[(mi, ii)]))
            else:
                items.append(item)
        meals.append(replace(meal, items=items))
    return PlanDay(meals=meals, targets=day.targets, within_tolerance=True)


def _meals_ok(old: PlanDay, new: PlanDay, meal_max_g: float) -> bool:
    """한 끼 무게와 끼니 사이 열량 나누기를 지키는지 (바꾸기 전보다 나빠지지만 않으면 돼요)."""
    open_kcal = sum(m.macros.kcal for m in new.meals if not any(i.fixed for i in m.items))
    share = sum(m.kcal_share for m in new.meals if not any(i.fixed for i in m.items)) or 1.0
    for a, b in zip(old.meals, new.meals, strict=True):
        if any(i.fixed for i in b.items) or not b.items:
            continue
        ideal = open_kcal * b.kcal_share / share
        off = abs(b.macros.kcal - ideal)
        if off > max(MEAL_SHARE_OFF * ideal, abs(a.macros.kcal - ideal)):
            return False
        grams = _grams(b)
        if grams > max(meal_max_g, _grams(a)):
            return False
    return True


def _grams(meal: PlanMeal) -> float:
    return sum((i.dish.serving_g or 0.0) * i.portion for i in meal.items)


def _cost(picker: RulePicker, day: PlanDay) -> float:
    """흠이 같은 답끼리 견줄 값: 새 주재료·자주 나온 재료(규칙 선택기의 벌점)와 하루 나트륨."""
    dishes = [i for m in day.meals for i in m.items if not i.fixed]
    sodium = sum(i.dish.sodium_mg * i.portion for i in dishes)
    return sum(picker.feature_cost(i.dish) for i in dishes) + max(0.0, sodium / SODIUM_DAY_MG - 1)


def _total(macros) -> Macros:
    out = Macros()
    for m in macros:
        out = out + m
    return out
