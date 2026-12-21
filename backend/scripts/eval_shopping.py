"""장보기 평가: 일주일 식단의 장보기 목록이 얼마나 알뜰한지 재요 (손으로 실행, 몇 분 걸려요).

목표 50개 중 앞 N개로 7일 식단을 만들고 장보기 목록(판매 단위)을 만들어 봐요.
- 재료 가짓수: 장볼 줄 수 (집에 있는 양념 빼고)
- 남는 양 비율: 남는 양 합 / 산 양 합
- 조금만 쓰고 남는 재료: 산 양의 20%도 안 쓰는 줄 수 (오래 두는 재료 빼고)
- 보관 기간이 지나서 쓰는 재료: 한 주 장을 첫날 한 번 본다고 할 때, 냉장 보관 기간
  (냉동해 두는 재료는 냉동 기간)이 지난 날에 쓰는 재료 수 (app/shelf_life.py)
- 하루 목표 허용 오차 안인 날의 비율 (알뜰하게 짜다가 영양을 놓치지 않는지)

적은 재료로 다양하게 (앱의 강점): 재료 가짓수는 적고 아래 다양성은 높아야 해요.
- 재료 1가지당 메뉴: 서로 다른 메뉴(밥 빼고) / 재료 가짓수
- 조리법 가짓수: 볶음·구이·국·무침·생채소 등 (planner/combo.cook_style)
- 주반찬 단백질 종류: 주반찬·한 그릇 요리의 단백질 재료(닭·돼지·소·생선 등) 가짓수
- 같은 날 같은 재료·같은 요리: 같은 날 다른 끼니에 재료와 조리법이 같은 메뉴가 나온 횟수
  (같은 재료라도 요리가 다르면 괜찮아요: 연어회 + 연어 구이)
- 같은 메뉴 다시 나옴: 밥 빼고 같은 메뉴가 또 나온 횟수, 그중 오늘·다음 날에 또 나온 횟수
- 같은 재료·같은 조리법: 양배추볶음 + 돼지고기 양배추볶음처럼 주재료와 조리법이 같은
  다른 메뉴가 더 나온 횟수
- 가장 많이 나온 주재료가 나온 끼니 비율

    uv run python -m scripts.eval_shopping --count 12
    uv run python -m scripts.eval_shopping --set LEFTOVER_BONUS=6 --set WASTE_PENALTY=3  # 바꿔 보기
    uv run python -m scripts.eval_shopping --carry   # 다음 주 식단으로 남은 재료 넘기기 효과

--carry: 첫 주에 산 재료가 다 남은 대로 둘째 주 식단을 만들어, 남은 재료를 넘겨줄 때와
안 넘겨줄 때 둘째 주에 새로 사는 줄 수·양과 첫 주 남은 재료를 얼마나 쓰는지 비교해요.
"""

import argparse
import statistics
from datetime import date, timedelta

from app.display import buy_label
from app.planner import basket as basket_mod
from app.planner import rule_picker
from app.planner import week as week_mod
from app.planner.candidates import filter_candidates
from app.planner.catalog import load_catalog, load_shopping_refs
from app.planner.combo import cook_style, feature_foods, protein_family
from app.planner.rule_picker import seed_for
from app.planner.shopping import build_shopping_list, merge_needs, needs_for
from app.planner.templates import PLAIN_RICE_TAG
from app.planner.week import plan_days, plan_days_with_basket
from app.shelf_life import shelf_life
from scripts._common import run_db
from scripts.eval_engine import targets_50

LOW_USE = 0.2


async def _evaluate(session, count: int, basket: bool = True, n_days: int = 7) -> None:
    catalog = await load_catalog(session)
    start = date(2027, 1, 4)
    lines_n, waste, low_use, spoiled, within, days = [], [], [], [], 0, 0
    variety = []
    per_food, styles, families, same_day, repeats, near, same_style, top_share = (
        [] for _ in range(8)
    )
    waste_short = []
    for idx, (targets, meals, allergens) in enumerate(targets_50()[:count]):
        cands = filter_candidates(catalog, allergens=allergens, familiar_only=True)
        make = plan_days_with_basket if basket else plan_days
        week = make(cands, targets, meals, start, seed_for(idx, start), n_days, prefer_easy=True)
        items = [(i.dish.id, i.portion) for d in week.days for m in d.meals for i in m.items]
        variety.append(
            len(
                {
                    i.dish.id
                    for d in week.days
                    for m in d.meals
                    for i in m.items
                    if i.dish.slot_role != "staple"
                }
            )
        )
        div = _diversity(week)
        styles.append(div["styles"])
        families.append(div["families"])
        same_day.append(div["same_day"])
        repeats.append(div["repeats"])
        near.append(div["near"])
        same_style.append(div["same_style"])
        top_share.append(div["top_share"])
        refs = await load_shopping_refs(session, {d for d, _ in items})
        needs = merge_needs(needs_for(items, refs.ingredients, whole=refs.whole), refs.canonical)
        lines = [
            ln
            for ln in build_shopping_list(
                needs, refs.foods, refs.purchase_units, refs.count_units, refs.aisle_order
            )
            if not ln.pantry
        ]
        bought = sum(ln.need_g + (ln.leftover_g or 0) for ln in lines)
        left = sum(ln.leftover_g or 0 for ln in lines)
        # 오래 두는 재료(다진마늘·양파·감자 등)는 남아도 다음 식단에서 써요
        spoil_left = sum(
            ln.leftover_g or 0
            for ln in lines
            if not shelf_life(refs.foods[ln.food_id].name, ln.aisle_code).long_keep
        )
        waste_short.append(spoil_left / bought if bought else 0)
        lines_n.append(len(lines))
        per_food.append(variety[-1] / len(lines) if lines else 0)
        waste.append(left / bought if bought else 0)
        low_use.append(
            sum(
                1
                for ln in lines
                if ln.need_g < LOW_USE * (ln.need_g + (ln.leftover_g or 0))
                and not shelf_life(refs.foods[ln.food_id].name, ln.aisle_code).long_keep
            )
        )
        late = {
            a.key
            for di, d in enumerate(week.days)
            for m in d.meals
            for i in m.items
            for a in i.dish.buy_amounts
            if di >= a.keep_days
        }
        spoiled.append(len(late))
        days += len(week.days)
        within += sum(1 for d in week.days if d.within_tolerance)
    print(f"식단 {count}개 ({n_days}일)")
    print(f"  재료 가짓수: 평균 {statistics.mean(lines_n):.1f}줄")
    print(f"  남는 양 비율: 평균 {statistics.mean(waste):.0%}")
    print(f"  그중 오래 못 두는 재료(버리게 될 양): 평균 {statistics.mean(waste_short):.0%}")
    print(
        f"  조금만 쓰고 남는 재료(산 양의 {LOW_USE:.0%} 미만): "
        f"평균 {statistics.mean(low_use):.1f}줄"
    )
    print(f"  보관 기간이 지나서 쓰는 재료: 평균 {statistics.mean(spoiled):.1f}가지")
    print(f"  서로 다른 메뉴(밥 빼고): 평균 {statistics.mean(variety):.1f}가지")
    print(f"  허용 오차 안인 날: {within}/{days} ({within / days:.0%})")
    print("  적은 재료로 다양하게")
    print(f"    재료 1가지당 메뉴: 평균 {statistics.mean(per_food):.2f}가지")
    print(f"    조리법 가짓수: 평균 {statistics.mean(styles):.1f}가지")
    print(f"    주반찬 단백질 종류: 평균 {statistics.mean(families):.1f}가지")
    print(f"    같은 날 같은 재료·같은 요리: 평균 {statistics.mean(same_day):.1f}번")
    print(f"    같은 메뉴 다시 나옴: 평균 {statistics.mean(repeats):.1f}번")
    print(f"    그중 하루 안에 다시 나옴(오늘·다음 날): 평균 {statistics.mean(near):.1f}번")
    print(f"    같은 재료·같은 조리법 다른 메뉴: 평균 {statistics.mean(same_style):.1f}번")
    print(f"    가장 많이 나온 주재료: 끼니의 평균 {statistics.mean(top_share):.0%}")


def _same_food_and_style(a, b) -> bool:
    """재료(주재료나 주반찬의 단백질 종류)와 조리법이 같은 두 메뉴 (combo.day_clash·day_same_food와
    같은 기준이지만, 앞선 버전 엔진도 같은 잣대로 재려고 여기 따로 둬요)."""
    if a.id == b.id or cook_style(a) != cook_style(b):
        return False
    if feature_foods(a) & feature_foods(b):
        return True
    roles = ("main", "one_dish")
    fam = protein_family(a)
    return (
        a.slot_role in roles
        and b.slot_role in roles
        and fam is not None
        and fam == protein_family(b)
        and "protein_boost" not in a.tags | b.tags
    )


def _diversity(week) -> dict[str, float]:
    """한 식단의 다양성 지표 (기본 밥은 빼요. 같은 날 겹침은 간식 끼니도 빼요)."""
    food_meals: dict[str, int] = {}
    style_dishes: dict[tuple[str, str], set[int]] = {}
    dish_days: dict[int, list[int]] = {}
    styles: set[str] = set()
    families: set[str] = set()
    same_day = meals = 0
    for di, d in enumerate(week.days):
        day_dishes: list[tuple[int, object]] = []
        for mi, m in enumerate(d.meals):
            snack = m.label.endswith("간식")
            if not snack:
                meals += 1
            foods: set[str] = set()
            for i in m.items:
                if PLAIN_RICE_TAG in i.dish.tags:
                    continue
                dish_days.setdefault(i.dish.id, []).append(di)
                styles.add(cook_style(i.dish))
                if i.dish.slot_role in ("main", "one_dish") and protein_family(i.dish):
                    families.add(protein_family(i.dish))
                for f in feature_foods(i.dish):
                    foods.add(f)
                    style_dishes.setdefault((f, cook_style(i.dish)), set()).add(i.dish.id)
                if not snack:
                    day_dishes.append((mi, i.dish))
            if not snack:
                for f in foods:
                    food_meals[f] = food_meals.get(f, 0) + 1
        same_day += sum(
            1
            for x, (ma, a) in enumerate(day_dishes)
            for mb, b in day_dishes[x + 1 :]
            if ma != mb and _same_food_and_style(a, b)
        )
    repeats = sum(len(v) - 1 for v in dish_days.values())
    near = sum(1 for v in dish_days.values() for a, b in zip(v, v[1:], strict=False) if b - a < 2)
    return {
        "styles": len(styles),
        "families": len(families),
        "same_day": same_day,
        "repeats": repeats,
        "near": near,
        "same_style": sum(len(ids) - 1 for ids in style_dishes.values()),
        "top_share": max(food_meals.values(), default=0) / meals if meals else 0,
    }


async def _week_lines(session, week, carried: dict[int, float] | None = None):
    """식단의 장보기 줄(양념 빼고). carried(재료 id → 남은 g)가 있으면 그만큼 덜 사요."""
    items = [(i.dish.id, i.portion) for d in week.days for m in d.meals for i in m.items]
    refs = await load_shopping_refs(session, {d for d, _ in items})
    needs = merge_needs(needs_for(items, refs.ingredients, whole=refs.whole), refs.canonical)
    used = 0.0
    for food_id, g in (carried or {}).items():
        use = min(g, needs.get(food_id, 0.0))
        used += use
        if food_id in needs:
            needs[food_id] -= use
    needs = {k: v for k, v in needs.items() if v > 0.05}
    lines = [
        ln
        for ln in build_shopping_list(
            needs, refs.foods, refs.purchase_units, refs.count_units, refs.aisle_order
        )
        if not ln.pantry
    ]
    return lines, refs, used


async def _evaluate_carry(session, count: int) -> None:
    catalog = await load_catalog(session)
    start = date(2027, 1, 4)
    nxt = start + timedelta(days=7)
    out = {"넘김": ([], [], []), "안 넘김": ([], [], [])}
    for idx, (targets, meals, allergens) in enumerate(targets_50()[:count]):
        cands = filter_candidates(catalog, allergens=allergens, familiar_only=True)
        week1 = plan_days_with_basket(cands, targets, meals, start, seed_for(idx, start))
        lines1, refs1, _ = await _week_lines(session, week1)
        carried: dict[int, float] = {}
        stock: dict[str, list[tuple[int, float]]] = {}
        for ln in lines1:
            food = refs1.foods[ln.food_id]
            last = shelf_life(food.name, food.aisle_code).usable_days - 1 - 7
            if (ln.leftover_g or 0) > 20 and last >= 0:
                carried[ln.food_id] = ln.leftover_g
                stock.setdefault(buy_label(food.name), []).append((last, ln.leftover_g))
        for name, start_stock in (("넘김", stock), ("안 넘김", None)):
            week2 = plan_days_with_basket(
                cands, targets, meals, nxt, seed_for(idx, nxt), start_stock=start_stock
            )
            lines2, _, used = await _week_lines(session, week2, carried)
            n, grams, use = out[name]
            n.append(len(lines2))
            grams.append(sum(ln.need_g + (ln.leftover_g or 0) for ln in lines2))
            use.append(used / sum(carried.values()) if carried else 0)
    print(f"식단 {count}개: 첫 주 남은 재료(보관 기간 안)로 둘째 주 식단 만들기")
    for name, (n, grams, use) in out.items():
        print(
            f"  {name}: 둘째 주 새로 살 줄 {statistics.mean(n):.1f}, "
            f"새로 살 양 {statistics.mean(grams) / 1000:.2f}kg, "
            f"남은 재료 쓴 비율 {statistics.mean(use):.0%}"
        )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--count", type=int, default=12)
    parser.add_argument(
        "--set",
        action="append",
        default=[],
        help="rule_picker 상수=값, basket.상수=값, week.BASKET_SCALES=0.8,1",
    )
    parser.add_argument("--no-basket", action="store_true", help="장바구니 없이 (비교용)")
    parser.add_argument("--days", type=int, default=7, help="식단 날 수 (무료 3일, 유료 7일)")
    parser.add_argument("--carry", action="store_true", help="다음 주로 남은 재료 넘기기 비교")
    args = parser.parse_args()
    for item in args.set:
        name, value = item.split("=")
        module = rule_picker
        if "." in name:
            mod, name = name.split(".")
            module = {"basket": basket_mod, "week": week_mod}[mod]
        old = getattr(module, name)
        setattr(
            module,
            name,
            tuple(float(v) for v in value.split(",")) if isinstance(old, tuple) else float(value),
        )
    if args.carry:
        run_db(lambda s: _evaluate_carry(s, args.count), commit=False)
    else:
        run_db(lambda s: _evaluate(s, args.count, not args.no_basket, args.days), commit=False)


if __name__ == "__main__":
    main()
