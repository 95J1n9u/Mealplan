"""M3 평가: 실제 Claude로 목표 여러 개의 일주일 식단을 만들어 검사 통과율, 다양성, 비용을 봐요.

돈이 들어요. 손으로만 실행해요. 자격 증명은 `ant auth login` 또는 backend/.env의 ANTHROPIC_API_KEY.

    uv run python -m scripts.eval_llm --model claude-haiku-5-5 --count 20
    uv run python -m scripts.eval_llm --model claude-sonnet-5-5 --count 20

목표는 scripts/eval_engine.py와 같은 50개 목록의 앞에서부터 --count개를 써요.
호출 기록은 llm_calls에 남겨요 (--no-log로 끄기).
"""

import argparse
import asyncio
import statistics
import time
from collections import Counter
from datetime import date

from app.db import SessionLocal, engine
from app.planner.ai_week import AiWeekResult, plan_week_ai
from app.planner.candidates import filter_candidates
from app.planner.catalog import load_catalog
from app.planner.llm import AnthropicLLM
from app.planner.llm_log import save_llm_call
from app.planner.llm_prompt import build_system_prompt
from app.planner.rule_picker import seed_for, under_week_limit
from app.planner.templates import day_template, fits_template
from app.planner.types import Dish
from scripts.eval_engine import targets_50

# 백만 토큰당 달러 (입력, 출력). 캐시 읽기는 입력의 10%, 캐시 쓰기는 125%로 어림해요.
PRICES = {
    "claude-haiku-5-5": (0.10, 0.50),
    "claude-sonnet-5-5": (2.00, 10.00),
    "claude-opus-5-5": (4.00, 20.00),
}
# 일부 목표에는 분류 선택을 넣어 "고른 분류만" 규칙도 확인해요.
CUISINE_SETS = ((), (), ("korean",), (), ("korean", "western"))


def final_check(result: AiWeekResult, allowed: dict[int, Dish], banned: set[str], meals: int):
    """완성된 식단을 처음부터 다시 검사해요 (대체 경로 포함 모든 식단이 통과해야 해요)."""
    slots = day_template(meals)
    weekly: Counter[int] = Counter()
    problems = []
    for di, day in enumerate(result.plan.days):
        seen: set[int] = set()
        for si, meal in enumerate(day.meals):
            ids = [i.dish.id for i in meal.items]
            if any(i not in allowed or allowed[i].allergens & banned for i in ids):
                problems.append((di, si, "not_allowed"))
            if seen & set(ids) or len(set(ids)) != len(ids):
                problems.append((di, si, "same_day_repeat"))
            seen |= set(ids)
            weekly.update(ids)
            if ids and not fits_template(
                [(allowed[i].slot_role, allowed[i].tags) for i in ids if i in allowed],
                slots[si].kind,
            ):
                problems.append((di, si, "template"))
    problems += [
        (None, None, f"weekly:{i}")
        for i, n in weekly.items()
        if i in allowed and not under_week_limit(allowed[i], n - 1)
    ]
    return problems


async def main_async(args) -> None:
    llm = AnthropicLLM(args.model, effort=args.effort)
    async with SessionLocal() as session:
        catalog = await load_catalog(session)
    system_tokens_hint = len(build_system_prompt(catalog))
    print(
        f"모델 {args.model}, effort {args.effort}, 메뉴 {len(catalog)}개 "
        f"(시스템 프롬프트 {system_tokens_hint:,}자)"
    )

    start = date(2027, 1, 4)
    rows = []
    started = time.perf_counter()
    for idx, (targets, meals, allergens) in enumerate(targets_50()[: args.count]):
        cuisines = CUISINE_SETS[idx % len(CUISINE_SETS)]
        allowed = filter_candidates(catalog, allergens=allergens, cuisines=cuisines)
        result = await plan_week_ai(
            llm,
            catalog=catalog,
            allowed=allowed,
            targets=targets,
            meals_per_day=meals,
            start_date=start,
            seed=seed_for(idx, start),
            banned_allergens=allergens,
            cuisines=cuisines,
        )
        problems = final_check(result, {d.id: d for d in allowed}, set(allergens), meals)
        call = result.call
        if call and not args.no_log:
            async with SessionLocal() as session:
                await save_llm_call(session, call)
                await session.commit()
        items = [i for d in result.plan.days for m in d.meals for i in m.items]
        dish_ids = [i.dish.id for i in items]
        within = sum(d.within_tolerance for d in result.plan.days)
        foods = {f for i in items for f in i.dish.food_ids}
        row = {
            "gen": result.plan.generator,
            "reason": result.fallback_reason,
            "refilled": len(result.plan.refilled),
            "meals": meals * len(result.plan.days),
            "problems": problems,
            "within": within,
            "days": len(result.plan.days),
            "unique": len(set(dish_ids)) / max(len(dish_ids), 1),
            "foods": len(foods),
            "non_korean": sum(i.dish.cuisine != "korean" for i in items) / max(len(items), 1),
            "call": call,
        }
        rows.append(row)
        status = call.status if call else "-"
        tok = (
            f"in {call.input_tokens} / cache {call.cache_read_tokens} / out {call.output_tokens}, "
            f"{call.latency_ms}ms"
            if call
            else "-"
        )
        print(
            f"#{idx:02d} {targets.kcal:.0f}kcal P{targets.protein:.0f} 끼니{meals} "
            f"알레르기{list(allergens)} 분류{list(cuisines)}: {row['gen']} ({status}"
            f"{', ' + row['reason'] if row['reason'] else ''}), 다시 채움 {row['refilled']}끼, "
            f"허용 오차 {within}/{row['days']}일, 서로 다른 메뉴 {row['unique']:.0%}, "
            f"검사 {'통과' if not problems else problems[:3]}, 토큰 {tok}"
        )
    elapsed = time.perf_counter() - started
    await engine.dispose()
    summarize(args.model, rows, elapsed)


def summarize(model: str, rows: list[dict], elapsed: float) -> None:
    n = len(rows)
    calls = [r["call"] for r in rows if r["call"]]
    llm_ok = sum(r["gen"] == "llm" for r in rows)
    passed = sum(not r["problems"] for r in rows)
    refilled = sum(r["refilled"] for r in rows)
    total_meals = sum(r["meals"] for r in rows)
    within = sum(r["within"] for r in rows)
    days = sum(r["days"] for r in rows)
    tok_in = sum(c.input_tokens or 0 for c in calls)
    tok_cache_r = sum(c.cache_read_tokens or 0 for c in calls)
    tok_cache_w = sum(c.cache_write_tokens or 0 for c in calls)
    tok_out = sum(c.output_tokens or 0 for c in calls)
    p_in, p_out = PRICES.get(model, (0.0, 0.0))
    cost = tok_in * p_in + tok_cache_r * p_in * 0.1 + tok_cache_w * p_in * 1.25 + tok_out * p_out
    cost /= 1_000_000
    latencies = sorted(c.latency_ms or 0 for c in calls)
    reasons = Counter(r["reason"] for r in rows if r["reason"])
    print("─" * 60)
    print(f"목표 {n}개, {elapsed:.0f}초")
    print(f"검사 통과 식단: {passed}/{n} (대체 경로 포함)")
    print(f"AI 식단으로 끝남: {llm_ok}/{n}, 규칙 식단으로 넘어감: {dict(reasons) or '없음'}")
    print(
        f"AI 끼니 중 다시 채운 끼니: {refilled}/{total_meals} "
        f"({refilled / max(total_meals, 1):.1%})"
    )
    print(f"허용 오차 안인 날: {within}/{days} ({within / max(days, 1):.1%})")
    print(
        f"다양성: 한 주 서로 다른 메뉴 비율 평균 {statistics.mean(r['unique'] for r in rows):.0%}, "
        f"한 주 재료 가짓수 평균 {statistics.mean(r['foods'] for r in rows):.0f}, "
        f"한식 외 메뉴 비율 평균 {statistics.mean(r['non_korean'] for r in rows):.0%}"
    )
    print(
        f"토큰: 입력 {tok_in:,}, 캐시 읽기 {tok_cache_r:,}, 캐시 쓰기 {tok_cache_w:,}, "
        f"출력 {tok_out:,} → 어림 비용 ${cost:.3f} (식단 하나 ${cost / max(n, 1):.4f})"
    )
    if latencies:
        p90 = latencies[min(len(latencies) - 1, int(len(latencies) * 0.9))]
        print(
            f"응답 시간: 중앙값 {statistics.median(latencies) / 1000:.1f}초, 90% {p90 / 1000:.1f}초"
        )
    print("M3 검사 기준:", "통과" if passed == n else "미달")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", default="claude-haiku-5-5")
    parser.add_argument("--effort", default="low", choices=["low", "medium", "high"])
    parser.add_argument("--count", type=int, default=20)
    parser.add_argument("--no-log", action="store_true")
    asyncio.run(main_async(parser.parse_args()))


if __name__ == "__main__":
    main()
