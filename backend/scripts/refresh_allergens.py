"""알레르기 규칙(app/allergens.py)을 바꾼 뒤 모든 재료에 다시 적용해요.

    uv run python -m scripts.refresh_allergens          # 미리보기
    uv run python -m scripts.refresh_allergens --apply  # 저장

새로 맞는 코드만 더하고, 이미 붙은 코드는 지우지 않아요 (알레르기는 넓게 붙이고 지우지 않음).
"""

import argparse
from collections import Counter

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert

from app.allergens import guess_allergens
from app.models import Food, FoodAllergen
from scripts._common import run_db


async def refresh(session) -> Counter:
    have = {
        (f, c)
        for f, c in (
            await session.execute(select(FoodAllergen.food_id, FoodAllergen.allergen_code))
        ).all()
    }
    added: Counter = Counter()
    rows = []
    for food_id, name, group in (
        await session.execute(select(Food.id, Food.name_ko, Food.food_group))
    ).all():
        for code in guess_allergens(name, group):
            if (food_id, code) not in have:
                rows.append({"food_id": food_id, "allergen_code": code})
                added[code] += 1
    if rows:
        await session.execute(insert(FoodAllergen).values(rows).on_conflict_do_nothing())
    return added


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="DB에 저장")
    args = parser.parse_args()
    added = run_db(refresh, commit=args.apply)
    print(
        f"{'저장함' if args.apply else '미리보기(저장 안 함)'}: "
        f"새로 붙은 알레르기 {sum(added.values())}개"
    )
    for code, n in added.most_common():
        print(f"  {code}: {n}")


if __name__ == "__main__":
    main()
