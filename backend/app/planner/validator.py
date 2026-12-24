"""서버 검사: AI가 고른 메뉴를 끼니마다 확인해요 (명세서 "4. 서버 검사와 고치기").

- 쓸 수 있는 메뉴(검수됨 + 금지 목록 밖 + 고른 분류)인지. 알레르기는 메뉴 재료로 다시 확인해요.
- 끼니 틀에 맞는지 (역할 조합, 개수 1~4)
- 같은 날 중복이 없고, 한 주 횟수(주반찬·한 그릇 요리·국은 1번, 반찬 2번, 간식 3번)를 지키는지
- 한 끼 안에 어색한 조합(planner/combo.py)이 없는지, 주반찬과 먹는 주식이 기본 밥인지
  (볶음밥·주먹밥 + 고기 반찬은 어색해요. 쓸 수 있는 기본 밥이 있을 때만 봐요)
- 고정한 끼니를 건드리지 않았는지, 날짜와 끼니 번호가 요청과 맞는지

같은 날·한 주에 겹친 메뉴만 있는 끼니는 버리지 않고, 겹친 메뉴를 같은 역할의 안 쓴 메뉴
(주재료가 비슷하고 쉬운 것 먼저)로 바꿔서 살려요. AI가 한 주 횟수를 자주 못 세서예요.
끼니 틀·밥·어색한 조합·국물 두 개에 걸린 끼니도 먼저 고쳐 봐요: 기본 밥으로 바꾸거나 더하기,
어색한 메뉴 하나를 같은 역할의 다른 메뉴로 바꾸기(곁반찬부터), 하나 빼기 순서예요.
하루 안의 기본 밥은 한 종류로 맞춰요 (고정한 끼니의 밥, 없으면 그날 AI가 가장 많이 고른 밥).
그 밖에 걸린 끼니는 AI를 다시 부르지 않고 규칙 선택기로 그 끼니만 다시 채워요.
통과한 끼니가 하나도 없을 때만 식단 전체를 규칙 선택기로 만들어요.
"""

from collections import Counter
from collections.abc import Iterable
from dataclasses import dataclass, field
from datetime import date

from app.planner.combo import meal_clashes
from app.planner.llm_prompt import WeekPick
from app.planner.rule_picker import fresh_this_week
from app.planner.templates import (
    BREAKFAST_LABEL,
    PLAIN_RICE_TAG,
    SlotSpec,
    fits_template,
    label_needs,
)
from app.planner.types import NEED_STEW, Dish, fits


@dataclass(frozen=True)
class Issue:
    date: str
    slot_index: int | None
    reason: str


@dataclass
class ValidatedWeek:
    # (날짜 번호, 끼니 번호) → 통과한 메뉴
    accepted: dict[tuple[int, int], list[Dish]] = field(default_factory=dict)
    # 다시 채워야 하는 끼니 (빠졌거나 검사에 걸림)
    failed: list[tuple[int, int]] = field(default_factory=list)
    issues: list[Issue] = field(default_factory=list)
    total: int = 0

    @property
    def fail_ratio(self) -> float:
        return len(self.failed) / self.total if self.total else 0.0

    @property
    def too_many_failed(self) -> bool:
        """통과한 끼니가 하나도 없을 때만 AI 식단을 버려요.

        예전에는 30%가 넘게 걸리면 통째로 버렸는데, 그러면 AI 식단이 거의 쓰이지 않았어요.
        이제 걸린 끼니만 규칙 선택기가 다시 채워요.
        """
        return self.total > 0 and not self.accepted


def validate_week(
    pick: WeekPick,
    *,
    dates: list[date],
    slots: tuple[SlotSpec, ...],
    allowed: dict[int, Dish],
    banned_allergens: Iterable[str] = (),
    fixed: dict[tuple[int, int], list[Dish]] | None = None,
    lunchbox: bool = False,
    catalog: dict[int, Dish] | None = None,
    solo: bool = False,
) -> ValidatedWeek:
    """allowed는 이 사용자가 쓸 수 있는 메뉴(후보 거르기를 통과한 것)예요.

    catalog(검수된 메뉴 전체)를 주면, allowed 밖의 메뉴(장바구니 밖, 알레르기 등)를 같은 역할의
    allowed 메뉴로 바꿔서 끼니를 살려요. 카탈로그에도 없는 번호는 빼요.

    끼니 조건도 강한 조건으로 봐요: 아침은 아침에 맞는 메뉴, lunchbox면 점심은 싸 가기 좋은 메뉴만.

    solo(1인 가구)면 한 끼 구성을 줄인 끼니 틀로 봐요 (넘치는 국·반찬은 고치기에서 빼요).

    fixed는 고정한 끼니의 메뉴로, 같은 날 중복과 한 주 횟수에 같이 셈해요.
    """
    fixed = fixed or {}
    banned = set(banned_allergens)
    out = ValidatedWeek()
    date_index = {d.isoformat(): i for i, d in enumerate(dates)}

    # 날짜별 AI 답 모으기 (같은 날짜·끼니가 두 번 나오면 처음 것만)
    by_slot: dict[tuple[int, int], list[int]] = {}
    for day in pick.days:
        di = date_index.get(day.date)
        if di is None:
            out.issues.append(Issue(day.date, None, "unknown_date"))
            continue
        for meal in day.meals:
            key = (di, meal.slot_index)
            if not 0 <= meal.slot_index < len(slots):
                out.issues.append(Issue(day.date, meal.slot_index, "unknown_slot"))
            elif key in fixed:
                out.issues.append(Issue(day.date, meal.slot_index, "fixed_slot_touched"))
            elif key in by_slot:
                out.issues.append(Issue(day.date, meal.slot_index, "duplicate_slot"))
            else:
                by_slot[key] = list(meal.dish_ids)

    week_counts: Counter[int] = Counter(d.id for dishes in fixed.values() for d in dishes)
    has_rice = any(PLAIN_RICE_TAG in d.tags for d in allowed.values())
    by_role: dict[str, list[Dish]] = {}
    for dish in sorted(allowed.values(), key=lambda x: x.id):
        by_role.setdefault(dish.slot_role, []).append(dish)
    for di, d in enumerate(dates):
        day_used = {dish.id for (fdi, _), dishes in fixed.items() if fdi == di for dish in dishes}
        for si, spec in enumerate(slots):
            key = (di, si)
            if key in fixed:
                continue
            out.total += 1
            ids = by_slot.get(key)
            need = label_needs(spec.label, lunchbox)
            reason = (
                "missing"
                if ids is None
                else _check_meal(
                    ids, spec, allowed, banned, day_used, week_counts, has_rice, need, solo
                )
            )
            if reason in REPAIRABLE:
                assert ids is not None
                ctx = (allowed, banned, day_used, week_counts, has_rice, need, solo)
                fixed_ids = _repair_meal(ids, spec, ctx, by_role, catalog)
                if fixed_ids is not None:
                    out.issues.append(Issue(d.isoformat(), si, f"{reason}_repaired"))
                    ids, reason = fixed_ids, None
            if reason:
                out.failed.append(key)
                out.issues.append(Issue(d.isoformat(), si, reason))
                continue
            assert ids is not None
            dishes = [allowed[i] for i in ids]
            out.accepted[key] = dishes
            day_used |= set(ids)
            week_counts.update(ids)
        if _unify_day_rice(out.accepted, di, len(slots), fixed):
            out.issues.append(Issue(d.isoformat(), None, "day_rice_unified"))
    return out


def _unify_day_rice(
    accepted: dict[tuple[int, int], list[Dish]],
    di: int,
    n_slots: int,
    fixed: dict[tuple[int, int], list[Dish]],
) -> bool:
    """이날 기본 밥을 한 종류로 맞춰요. 고정한 끼니의 밥이 먼저, 없으면 가장 많이 고른 밥
    (같으면 앞 끼니의 밥). 바꿨으면 True. 기본 밥은 주재료가 없다고 봐서 조합 검사는 그대로예요.
    """
    keys = [(di, si) for si in range(n_slots)]
    rice: dict[int, Dish] = {}
    counts: Counter[int] = Counter()
    for k in keys:
        for dish in fixed.get(k) or accepted.get(k) or []:
            if PLAIN_RICE_TAG in dish.tags:
                rice.setdefault(dish.id, dish)
                counts[dish.id] += 1
    if len(counts) <= 1:
        return False
    fixed_rice = [d for k in keys for d in fixed.get(k, []) if PLAIN_RICE_TAG in d.tags]
    order = list(rice)
    most = max(order, key=lambda i: (counts[i], -order.index(i)))
    target = fixed_rice[0] if fixed_rice else rice[most]
    changed = False
    for k in keys:
        if k in accepted:
            meal = accepted[k]
            new = [target if PLAIN_RICE_TAG in d.tags else d for d in meal]
            if [d.id for d in new] != [d.id for d in meal]:
                accepted[k] = new
                changed = True
    return changed


# 끼니를 버리지 않고 고쳐서 살리는 검사: 겹친 메뉴 바꾸기, 끼니 틀 맞추기(하나 빼기, 밥 더하기),
# 주반찬 끼니의 볶음밥을 기본 밥으로 바꾸기, 어색한 메뉴·국물 하나 바꾸거나 빼기
# 아침에 밥(주식) 말고 넣을 수 있는 메뉴 수 (아침은 가볍게)
BREAKFAST_MAX_DISHES = 2
REPAIRABLE = (
    "not_allowed",
    "meal_fit",
    "heavy_breakfast",
    "same_day_repeat",
    "weekly_repeat",
    "template",
    "rice",
    "combo",
    "two_liquids",
)
REPLACE_SCAN = 60
# 어색한 조합을 고칠 때 바꿔 볼 순서 (곁반찬부터, 주반찬·한 그릇 요리는 마지막)
SWAP_ORDER = {"side": 0, "snack": 1, "soup": 2, "staple": 3, "main": 4, "one_dish": 5}


def _repair_meal(
    ids: list[int], spec: SlotSpec, ctx, by_role, catalog: dict[int, Dish] | None = None
) -> list[int] | None:
    """고친 메뉴 번호 목록을 돌려줘요. 모든 검사를 넘는 걸 못 찾으면 None."""
    allowed, banned, day_used, week_counts, _has_rice, need, _solo = ctx

    def ok(cand: list[int]) -> bool:
        return not _check_meal(cand, spec, *ctx)

    if any(i not in allowed for i in ids):
        if catalog is None:
            return None
        ids = _swap_outside(ids, allowed, catalog, banned, day_used, week_counts, by_role, need)
        if not ids:
            return None
    base = _replace_repeats(ids, allowed, banned, day_used, week_counts, by_role, need)
    if base is None:
        return None
    rice = [d for d in by_role.get("staple", []) if PLAIN_RICE_TAG in d.tags]
    tries: list[list[int]] = [base]
    if rice:
        # 기본 밥이 아닌 주식을 기본 밥으로, 주식이 없으면 기본 밥을 더해요
        swapped = [rice[0].id if allowed[i].slot_role == "staple" else i for i in base]
        tries.append(swapped)
        if all(allowed[i].slot_role != "staple" for i in base):
            tries.append([rice[0].id, *base])
    for t in tries:
        if ok(t):
            return t
    # 어색한 메뉴 하나를 같은 역할의 다른 메뉴로 바꿔 보기 (곁반찬부터)
    for t in tries:
        for pos in sorted(range(len(t)), key=lambda p: SWAP_ORDER.get(allowed[t[p]].slot_role, 9)):
            for c in _swap_candidates(t, pos, allowed, banned, day_used, week_counts, by_role):
                cand = [*t[:pos], c.id, *t[pos + 1 :]]
                if ok(cand):
                    return cand
    # 하나씩 빼 보기 (곁반찬·간식부터)
    for t in tries:
        for i in sorted(t, key=lambda x: SWAP_ORDER.get(allowed[x].slot_role, 9)):
            rest = [x for x in t if x != i]
            if rest and ok(rest):
                return rest
    return None


def _swap_outside(
    ids: list[int],
    allowed: dict[int, Dish],
    catalog: dict[int, Dish],
    banned: set[str],
    day_used: set[int],
    week_counts: Counter[int],
    by_role: dict[str, list[Dish]],
    need: frozenset[str],
) -> list[int]:
    """allowed 밖의 메뉴를 같은 역할의 allowed 메뉴로 바꿔요 (주재료가 많이 겹치는 것 먼저).

    맞는 메뉴가 없거나 카탈로그에도 없는 번호는 빼요.
    """
    out: list[int] = []
    day_foods = {f for x in day_used if x in allowed for f in allowed[x].main_foods}
    for pos, i in enumerate(ids):
        if i in allowed:
            out.append(i)
            continue
        orig = catalog.get(i)
        if orig is None:
            continue
        taken = set(out) | set(ids) | day_used
        others = [allowed[x] for x in out] + [allowed[x] for x in ids[pos + 1 :] if x in allowed]
        same = set(orig.main_foods)
        cands = sorted(
            (
                c
                for c in by_role.get(orig.slot_role, [])
                if c.id not in taken
                and not c.allergens & banned
                and fresh_this_week(c, week_counts[c.id])
                and fits(c, need)
                and not c.unusual
                and (PLAIN_RICE_TAG in c.tags) == (PLAIN_RICE_TAG in orig.tags)
            ),
            # 같은 날 다른 끼니에 나온 주재료는 피하고(점심 닭안심 구이, 저녁 닭안심 볶음처럼
            # 겹쳤어요), 그다음 원래 메뉴와 주재료가 겹치는 것 먼저
            key=lambda c: (
                bool(day_foods & set(c.main_foods)),
                -len(same & set(c.main_foods)),
                c.effort,
                c.liquid,
                c.id,
            ),
        )
        for c in cands[:REPLACE_SCAN]:
            if not meal_clashes([*others, c]):
                out.append(c.id)
                break
    return out


def _swap_candidates(
    ids: list[int],
    pos: int,
    allowed: dict[int, Dish],
    banned: set[str],
    day_used: set[int],
    week_counts: Counter[int],
    by_role: dict[str, list[Dish]],
) -> list[Dish]:
    """ids[pos] 자리에 넣어 볼 같은 역할의 메뉴.

    끼니 안 다른 메뉴와 어색하지 않은 것만, 쉬운 것 먼저예요.
    """
    dish = allowed[ids[pos]]
    others = [allowed[x] for p, x in enumerate(ids) if p != pos]
    taken = set(ids) | day_used
    out = [
        c
        for c in by_role.get(dish.slot_role, [])
        if c.id not in taken
        and not c.allergens & banned
        and fresh_this_week(c, week_counts[c.id])
        and not c.unusual
        and PLAIN_RICE_TAG not in c.tags
    ]
    out.sort(key=lambda c: (c.effort, c.liquid, c.id))
    return [c for c in out[: REPLACE_SCAN * 2] if not meal_clashes([*others, c])][:REPLACE_SCAN]


def _replace_repeats(
    ids: list[int],
    allowed: dict[int, Dish],
    banned: set[str],
    day_used: set[int],
    week_counts: Counter[int],
    by_role: dict[str, list[Dish]],
    need: frozenset[str] = frozenset(),
) -> list[int] | None:
    """겹친 메뉴(같은 끼니·같은 날 중복, 한 주 횟수 넘김)와 끼니 조건(아침·도시락)에 맞지 않는
    메뉴를 같은 역할의 다른 메뉴로 바꿔요.

    주식은 기본 밥 먼저, 그 밖에는 주재료가 많이 겹치고 쉬운 것 먼저 보되, 끼니 안의 다른 메뉴와
    어색한 조합이 되지 않는 걸 골라요. 못 찾으면 None.
    """
    out: list[int] = []
    for pos, i in enumerate(ids):
        dish = allowed[i]
        plain = PLAIN_RICE_TAG in dish.tags
        if (
            i not in out
            and (plain or i not in day_used)
            and fresh_this_week(dish, week_counts[i])
            and fits(dish, need)
        ):
            out.append(i)
            continue
        taken = set(out) | set(ids) | day_used
        same = set(dish.main_foods)
        others = [allowed[x] for x in out] + [allowed[x] for x in ids[pos + 1 :]]
        candidates = sorted(
            (
                c
                for c in by_role.get(dish.slot_role, [])
                if c.id not in taken
                and not c.allergens & banned
                and fresh_this_week(c, week_counts[c.id])
                and fits(c, need)
                and not c.unusual
            ),
            key=lambda c: (
                PLAIN_RICE_TAG not in c.tags,
                -len(same & set(c.main_foods)),
                c.effort,
                c.liquid,
                c.id,
            ),
        )[:REPLACE_SCAN]
        pick = next((c for c in candidates if not meal_clashes([*others, c])), None)
        if pick is None:
            return None
        out.append(pick.id)
    return out


def _check_meal(
    ids: list[int],
    spec: SlotSpec,
    allowed: dict[int, Dish],
    banned: set[str],
    day_used: set[int],
    week_counts: Counter[int],
    has_rice: bool = False,
    need: frozenset[str] = frozenset(),
    solo: bool = False,
) -> str | None:
    if not ids:
        return "empty"
    for i in ids:
        dish = allowed.get(i)
        if dish is None:
            return "not_allowed"
        if dish.allergens & banned:
            return "allergen"
        if not fits(dish, need):
            return "meal_fit"  # 아침에 무거운 메뉴, 도시락에 싸기 어려운 메뉴
    # 기본 밥(흰쌀밥 등)은 같은 날 점심·저녁에 또 나와도 돼요
    repeated = {i for i in day_used & set(ids) if PLAIN_RICE_TAG not in allowed[i].tags}
    if len(set(ids)) != len(ids) or repeated:
        return "same_day_repeat"
    if not all(fresh_this_week(allowed[i], week_counts[i]) for i in ids):
        return "weekly_repeat"
    if not fits_template([(allowed[i].slot_role, allowed[i].tags) for i in ids], spec.kind, solo):
        return "template"
    roles = {d.slot_role for d in (allowed[i] for i in ids)}
    if (
        solo
        and spec.kind == "meal"
        and "soup" in roles
        and not roles & {"main", "one_dish"}
        and not all(fits(allowed[i], frozenset({NEED_STEW})) for i in ids)
    ):
        # 1인 가구의 "밥 + 찌개" 끼니는 건더기가 든든한 찌개만 (콩나물국 하나로는 모자라요)
        return "template"
    if sum(allowed[i].liquid for i in ids) > 1:
        return "two_liquids"  # 국물 요리는 한 끼에 하나만
    dishes = [allowed[i] for i in ids]
    if meal_clashes(dishes):
        return "combo"
    if spec.label == BREAKFAST_LABEL and sum(d.slot_role != "staple" for d in dishes) > (
        BREAKFAST_MAX_DISHES
    ):
        return "heavy_breakfast"  # 아침은 밥 + 메뉴 2개까지
    if (
        has_rice
        and "main" in roles
        and any(d.slot_role == "staple" and PLAIN_RICE_TAG not in d.tags for d in dishes)
    ):
        return "rice"
    return None
