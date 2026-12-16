"""서버 검사: AI가 고른 메뉴를 끼니마다 확인해요 (명세서 "4. 서버 검사와 고치기").

- 쓸 수 있는 메뉴(검수됨 + 금지 목록 밖 + 고른 분류)인지. 알레르기는 메뉴 재료로 다시 확인해요.
- 끼니 틀에 맞는지 (역할 조합, 개수 1~4)
- 같은 날 중복이 없고, 한 주 횟수(주반찬·한 그릇 요리·국은 1번, 반찬 2번, 간식 3번)를 지키는지
- 한 끼 안에 어색한 조합(planner/combo.py)이 없는지, 주반찬과 먹는 주식이 기본 밥인지
  (볶음밥·주먹밥 + 고기 반찬은 어색해요. 쓸 수 있는 기본 밥이 있을 때만 봐요)
- 고정한 끼니를 건드리지 않았는지, 날짜와 끼니 번호가 요청과 맞는지

같은 날·한 주에 겹친 메뉴만 있는 끼니는 버리지 않고, 겹친 메뉴를 같은 역할의 안 쓴 메뉴
(주재료가 비슷하고 쉬운 것 먼저)로 바꿔서 살려요. AI가 한 주 횟수를 자주 못 세서예요.
그 밖에 걸린 끼니는 AI를 다시 부르지 않고 규칙 선택기로 그 끼니만 다시 채워요.
걸린 끼니가 전체의 30%를 넘으면 식단 전체를 규칙 선택기로 만들어요.
"""

from collections import Counter
from collections.abc import Iterable
from dataclasses import dataclass, field
from datetime import date

from app.planner.combo import meal_clashes
from app.planner.llm_prompt import WeekPick
from app.planner.rule_picker import fresh_this_week
from app.planner.templates import PLAIN_RICE_TAG, SlotSpec, fits_template
from app.planner.types import Dish

MAX_FAIL_RATIO = 0.30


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
        return self.fail_ratio > MAX_FAIL_RATIO


def validate_week(
    pick: WeekPick,
    *,
    dates: list[date],
    slots: tuple[SlotSpec, ...],
    allowed: dict[int, Dish],
    banned_allergens: Iterable[str] = (),
    fixed: dict[tuple[int, int], list[Dish]] | None = None,
) -> ValidatedWeek:
    """allowed는 이 사용자가 쓸 수 있는 메뉴(후보 거르기를 통과한 것)예요.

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
            reason = (
                "missing"
                if ids is None
                else _check_meal(ids, spec, allowed, banned, day_used, week_counts, has_rice)
            )
            if reason in REPAIRABLE:
                assert ids is not None
                fixed_ids = _replace_repeats(ids, allowed, banned, day_used, week_counts, by_role)
                if fixed_ids is not None and not _check_meal(
                    fixed_ids, spec, allowed, banned, day_used, week_counts, has_rice
                ):
                    out.issues.append(Issue(d.isoformat(), si, "repeat_replaced"))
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
    return out


REPAIRABLE = ("same_day_repeat", "weekly_repeat")


def _replace_repeats(
    ids: list[int],
    allowed: dict[int, Dish],
    banned: set[str],
    day_used: set[int],
    week_counts: Counter[int],
    by_role: dict[str, list[Dish]],
) -> list[int] | None:
    """겹친 메뉴(같은 끼니·같은 날 중복, 한 주 횟수 넘김)를 같은 역할의 다른 메뉴로 바꿔요.

    바꿀 메뉴는 주재료가 많이 겹치고, 쉽고, 낯설지 않은 것 먼저예요. 못 찾으면 None.
    """
    if any(i not in allowed for i in ids):
        return None
    out: list[int] = []
    for i in ids:
        dish = allowed[i]
        if i not in out and i not in day_used and fresh_this_week(dish, week_counts[i]):
            out.append(i)
            continue
        taken = set(out) | set(ids) | day_used
        same = set(dish.main_foods)
        candidates = [
            c
            for c in by_role.get(dish.slot_role, [])
            if c.id not in taken
            and not c.allergens & banned
            and fresh_this_week(c, week_counts[c.id])
            and not c.unusual
        ]
        if not candidates:
            return None
        best = min(
            candidates, key=lambda c: (-len(same & set(c.main_foods)), c.effort, c.liquid, c.id)
        )
        out.append(best.id)
    return out


def _check_meal(
    ids: list[int],
    spec: SlotSpec,
    allowed: dict[int, Dish],
    banned: set[str],
    day_used: set[int],
    week_counts: Counter[int],
    has_rice: bool = False,
) -> str | None:
    if not ids:
        return "empty"
    for i in ids:
        dish = allowed.get(i)
        if dish is None:
            return "not_allowed"
        if dish.allergens & banned:
            return "allergen"
    if len(set(ids)) != len(ids) or day_used & set(ids):
        return "same_day_repeat"
    if not all(fresh_this_week(allowed[i], week_counts[i]) for i in ids):
        return "weekly_repeat"
    if not fits_template([(allowed[i].slot_role, allowed[i].tags) for i in ids], spec.kind):
        return "template"
    if sum(allowed[i].liquid for i in ids) > 1:
        return "two_liquids"  # 국물 요리는 한 끼에 하나만
    dishes = [allowed[i] for i in ids]
    if meal_clashes(dishes):
        return "combo"
    roles = {d.slot_role for d in dishes}
    if (
        has_rice
        and "main" in roles
        and any(d.slot_role == "staple" and PLAIN_RICE_TAG not in d.tags for d in dishes)
    ):
        return "rice"
    return None
