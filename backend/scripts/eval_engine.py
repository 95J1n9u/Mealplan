"""M2 완료 기준 확인: AI 없이 목표 50개로 일주일 식단을 만들어 허용 오차 안인 날 비율을 봐요.

    uv run python -m scripts.eval_engine [--days 7] [--verbose] [--meal-prep 3]

--meal-prep N: 점심을 N일분씩 같은 메뉴로 반복하는 밀프렙 식단으로 같은 기준을 봐요.

기준: 전체 날의 95% 이상이 허용 오차 안이고, 단백질이 목표 아래인 날이 하나도 없어요.
"""

import argparse
import statistics
import time
from collections import Counter
from datetime import date

from app.planner.candidates import filter_candidates
from app.planner.catalog import load_catalog
from app.planner.rule_picker import seed_for
from app.planner.templates import PLAIN_RICE_TAG, day_template
from app.planner.types import MealPrep, Targets
from app.planner.week import plan_days_with_basket
from scripts._common import run_db

# (kcal, 단백질 비율, 지방 비율, 끼니 수, 알레르기) 50개. 탄수화물은 나머지 열량.
KCALS = (1400, 1600, 1800, 2000, 2200, 2400, 2600, 2800, 3000, 3200)
PROTEIN_RATIOS = (0.20, 0.25, 0.30)
FAT_RATIOS = (0.20, 0.25, 0.30)
MEALS = (2, 3, 4, 5)
ALLERGEN_SETS = ((), ("egg",), ("milk",), ("shrimp", "crab", "shellfish"), ("wheat",))


def targets_50() -> list[tuple[Targets, int, tuple[str, ...]]]:
    out = []
    for i in range(50):
        kcal = KCALS[i % len(KCALS)]
        p_ratio = PROTEIN_RATIOS[(i // 2) % len(PROTEIN_RATIOS)]
        f_ratio = FAT_RATIOS[(i // 3) % len(FAT_RATIOS)]
        protein = round(kcal * p_ratio / 4)
        fat = round(kcal * f_ratio / 9)
        carb = round((kcal - protein * 4 - fat * 9) / 4)
        out.append(
            (
                Targets(kcal, protein, carb, fat),
                MEALS[(i // 5) % len(MEALS)],
                ALLERGEN_SETS[(i // 7) % len(ALLERGEN_SETS)],
            )
        )
    return out


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--days", type=int, default=7)
    parser.add_argument("--verbose", action="store_true")
    parser.add_argument("--easy", action="store_true", help="쉬운 요리 위주로 짜기")
    parser.add_argument("--meal-prep", type=int, choices=range(2, 8), help="점심을 N일분씩 반복")
    parser.add_argument("--only", type=int, nargs="*", help="이 번호 목표만 (빠르게 다시 볼 때)")
    args = parser.parse_args()

    catalog = run_db(load_catalog)
    start = date(2027, 1, 4)
    total_days = within = protein_short = 0
    meal_grams: list[float] = []
    double_liquid = 0
    # 주반찬이 있는데 밥(주식)이 빠진 끼니, 기본 밥이 두 종류 이상인 날
    no_rice_meals = mixed_rice_days = 0
    efforts: Counter[int] = Counter()
    # 끼니 수별 (즉석밥 두 개인 끼니, 밥이 있는 끼니)
    double_rice: Counter[int] = Counter()
    big_rice: Counter[int] = Counter()
    rice_meals: Counter[int] = Counter()
    started = time.perf_counter()
    for idx, (targets, meals, allergens) in enumerate(targets_50()):
        if args.only and idx not in args.only:
            continue
        cands = filter_candidates(
            catalog, allergens=allergens, easy_only=args.easy, familiar_only=True
        )
        prep = None
        if args.meal_prep:
            lunch = [i for i, s in enumerate(day_template(meals)) if s.label == "점심"]
            prep = MealPrep(slots=tuple(lunch), batch_days=args.meal_prep)
        week = plan_days_with_basket(
            cands,
            targets,
            meals,
            start,
            seed_for(idx, start),
            days=args.days,
            prep=prep,
            prefer_easy=args.easy,
        )
        ok = sum(d.within_tolerance for d in week.days)
        short = sum(d.macros.protein < targets.protein - 1e-6 for d in week.days)
        total_days += len(week.days)
        for day in week.days:
            rice = {i.dish.id for m in day.meals for i in m.items if PLAIN_RICE_TAG in i.dish.tags}
            mixed_rice_days += len(rice) > 1
            for meal in day.meals:
                roles = {i.dish.slot_role for i in meal.items}
                no_rice_meals += "main" in roles and "staple" not in roles
                if meal.label in ("아침", "점심", "저녁"):
                    meal_grams.append(meal.grams)
                double_liquid += sum(i.dish.liquid for i in meal.items) > 1
                for item in meal.items:
                    ch = item.dish.portion_choices
                    if PLAIN_RICE_TAG in item.dish.tags and ch:
                        rice_meals[meals] += 1
                        double_rice[meals] += len(ch) > 1 and item.portion >= ch[-1] - 1e-6
                        big_rice[meals] += len(ch) > 2 and abs(item.portion - ch[1]) < 1e-6
                for item in meal.items:
                    efforts[item.dish.effort] += 1
        within += ok
        protein_short += short
        if args.verbose or ok < len(week.days):
            worst = max(week.days, key=lambda d: abs(d.macros.kcal - targets.kcal))
            m = worst.macros.rounded()
            print(
                f"#{idx:02d} 목표 {targets.kcal:.0f}kcal P{targets.protein:.0f} "
                f"C{targets.carb:.0f} F{targets.fat:.0f} 끼니{meals} 알레르기{list(allergens)}: "
                f"{ok}/{len(week.days)}일 통과, 단백질 부족 {short}일 "
                f"(가장 먼 날 {m.kcal}kcal P{m.protein} C{m.carb} F{m.fat})"
            )
    elapsed = time.perf_counter() - started
    rate = within / total_days * 100
    print(
        f"메뉴 {len(catalog)}개, 목표 50개 × {args.days}일 = {total_days}일: "
        f"허용 오차 안 {within}일 ({rate:.1f}%), 단백질 부족 {protein_short}일, {elapsed:.1f}초"
    )
    meal_grams.sort()
    p90 = meal_grams[int(len(meal_grams) * 0.9)]
    over = sum(g > 900 for g in meal_grams)
    print(
        f"한 끼 무게: 평균 {statistics.mean(meal_grams):.0f}g, 상위10% {p90:.0f}g, "
        f"최대 {meal_grams[-1]:.0f}g, 900g 넘는 끼니 {over}/{len(meal_grams)}, "
        f"국물 요리 두 개인 끼니 {double_liquid}"
    )
    print(
        f"밥: 주반찬이 있는데 밥이 빠진 끼니 {no_rice_meals}, "
        f"기본 밥이 두 종류 이상인 날 {mixed_rice_days}"
    )
    print(
        "즉석밥 두 개 / 큰 공기인 끼니 (하루 끼니 수별): "
        + ", ".join(
            f"{k}끼 {double_rice[k]}/{big_rice[k]}/{rice_meals[k]}" for k in sorted(rice_meals)
        )
    )
    n_items = sum(efforts.values())
    print(
        "만들기 난이도 (식사·간식 전체 메뉴): "
        + ", ".join(
            f"{name} {efforts[k] / n_items * 100:.0f}%"
            for k, name in ((1, "쉬움"), (2, "보통"), (3, "어려움"))
        )
    )
    passed = rate >= 95 and protein_short == 0
    print("M2 완료 기준:", "통과" if passed else "미달")


if __name__ == "__main__":
    main()
