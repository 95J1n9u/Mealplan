"""장보기 평가: 일주일 식단의 장보기 목록이 얼마나 알뜰한지 재요 (손으로 실행, 몇 분 걸려요).

목표 50개 중 앞 N개로 7일 식단을 만들고 장보기 목록(판매 단위)을 만들어 봐요.
- 재료 가짓수: 장볼 줄 수 (집에 있는 양념 빼고)
- 남는 양 비율: 남는 양 합 / 산 양 합
- 조금만 쓰고 남는 재료: 산 양의 20%도 안 쓰는 줄 수
- 보관 기간이 지나서 쓰는 재료: 한 주 장을 첫날 한 번 본다고 할 때, 냉장 보관 기간
  (냉동해 두는 재료는 냉동 기간)이 지난 날에 쓰는 재료 수 (app/shelf_life.py)
- 하루 목표 허용 오차 안인 날의 비율 (알뜰하게 짜다가 영양을 놓치지 않는지)

    uv run python -m scripts.eval_shopping --count 12
    uv run python -m scripts.eval_shopping --set LEFTOVER_BONUS=6 --set WASTE_PENALTY=3  # 바꿔 보기
"""

import argparse
import statistics
from datetime import date

from app.planner import rule_picker
from app.planner.candidates import filter_candidates
from app.planner.catalog import load_catalog, load_shopping_refs
from app.planner.rule_picker import seed_for
from app.planner.shopping import build_shopping_list, merge_needs, needs_for
from app.planner.week import plan_days
from scripts._common import run_db
from scripts.eval_engine import targets_50

LOW_USE = 0.2


async def _evaluate(session, count: int) -> None:
    catalog = await load_catalog(session)
    start = date(2027, 1, 4)
    lines_n, waste, low_use, spoiled, within, days = [], [], [], [], 0, 0
    for idx, (targets, meals, allergens) in enumerate(targets_50()[:count]):
        cands = filter_candidates(catalog, allergens=allergens, familiar_only=True)
        week = plan_days(cands, targets, meals, start, seed_for(idx, start))
        items = [(i.dish.id, i.portion) for d in week.days for m in d.meals for i in m.items]
        refs = await load_shopping_refs(session, {d for d, _ in items})
        needs = merge_needs(needs_for(items, refs.ingredients), refs.canonical)
        lines = [
            ln
            for ln in build_shopping_list(
                needs, refs.foods, refs.purchase_units, refs.count_units, refs.aisle_order
            )
            if not ln.pantry
        ]
        bought = sum(ln.need_g + (ln.leftover_g or 0) for ln in lines)
        left = sum(ln.leftover_g or 0 for ln in lines)
        lines_n.append(len(lines))
        waste.append(left / bought if bought else 0)
        low_use.append(
            sum(1 for ln in lines if ln.need_g < LOW_USE * (ln.need_g + (ln.leftover_g or 0)))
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
    print(f"식단 {count}개 (7일)")
    print(f"  재료 가짓수: 평균 {statistics.mean(lines_n):.1f}줄")
    print(f"  남는 양 비율: 평균 {statistics.mean(waste):.0%}")
    print(
        f"  조금만 쓰고 남는 재료(산 양의 {LOW_USE:.0%} 미만): "
        f"평균 {statistics.mean(low_use):.1f}줄"
    )
    print(f"  보관 기간이 지나서 쓰는 재료: 평균 {statistics.mean(spoiled):.1f}가지")
    print(f"  허용 오차 안인 날: {within}/{days} ({within / days:.0%})")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--count", type=int, default=12)
    parser.add_argument("--set", action="append", default=[], help="rule_picker 상수=값")
    args = parser.parse_args()
    for item in args.set:
        name, value = item.split("=")
        setattr(rule_picker, name, float(value))
    run_db(lambda s: _evaluate(s, args.count), commit=False)


if __name__ == "__main__":
    main()
