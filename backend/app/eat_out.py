"""밖에서 먹는 메뉴: 자주 먹는 90가지 (eat_out.csv)와 식약처 표의 1인분 바로잡기.

식약처 음식 표에는 급식 조사(한 끼에 여러 반찬 중 하나, 김치찌개 200g)와 식당 1인분이 섞여 있고,
가공식품에는 2kg짜리 업소용 봉지도 있어요. 표의 무게를 그대로 1인분으로 쓰면 김치찌개 38kcal,
수제비 4,900kcal처럼 나왔어요 (2027-01-01).

- 자주 먹는 메뉴는 식당 기준 줄(log_code)과 한 그릇 무게(grams)를 사람이 골라 뒀어요.
  영양은 언제나 log_foods의 100g당 값 × 무게예요 (숫자를 적어 두지 않아요).
- 나머지는 serving_grams가 이상한 무게만 보통 먹는 양으로 바꿔요.
- allergens·foods는 외식 메뉴 룰렛이 알레르기·싫어하는 재료를 빼는 데 써요.
"""

import csv
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

from app.name_search import norm_name

CSV_PATH = Path(__file__).with_name("eat_out.csv")


@dataclass(frozen=True)
class EatOutMenu:
    name: str
    aliases: tuple[str, ...]
    category: str
    log_code: str
    grams: float
    allergens: frozenset[str]
    foods: tuple[str, ...]

    @property
    def keys(self) -> tuple[str, ...]:
        return tuple(norm_name(n) for n in (self.name, *self.aliases))


def _split(raw: str) -> tuple[str, ...]:
    return tuple(x for x in raw.split(";") if x)


@lru_cache
def eat_out_menus() -> tuple[EatOutMenu, ...]:
    with CSV_PATH.open(encoding="utf-8", newline="") as f:
        return tuple(
            EatOutMenu(
                name=r["name"],
                aliases=_split(r["aliases"]),
                category=r["category"],
                log_code=r["log_code"],
                grams=float(r["grams"]),
                allergens=frozenset(_split(r["allergens"])),
                foods=_split(r["foods"]),
            )
            for r in csv.DictReader(f)
        )


def find_eat_out(terms: list[str], limit: int) -> list[EatOutMenu]:
    """이름이나 다른 이름이 같은 메뉴 먼저, 그다음 이름에 들어 있는 메뉴 (한 글자는 같을 때만)."""
    same = [m for m in eat_out_menus() if any(t in m.keys for t in terms)]
    inside = [
        m
        for m in eat_out_menus()
        if m not in same and any(len(t) >= 2 and t in norm_name(m.name) for t in terms)
    ]
    return (same + inside)[:limit]


# 음식(dish) 코드의 두 번째 글자: 1·3·4는 식당·시판 기준, 2는 카페·빵집 제품,
# 5·6·7은 급식 조사라 한 접시가 아주 작아요
CANTEEN_CODES = ("D5", "D6", "D7")

# 식당 1인분(무리마다 식당 기준 줄의 중앙값)과, 이보다 적으면 1인분이 아닌 것으로 보는 무게
DISH_SERVING: dict[str, tuple[float, float]] = {
    "찌개 및 전골류": (400, 250),
    "국 및 탕류": (400, 250),
    "면 및 만두류": (550, 200),
    "죽 및 스프류": (400, 200),
    "볶음류": (180, 90),
    "구이류": (180, 90),
    "튀김류": (200, 90),
    "찜류": (230, 110),
    "전·적 및 부침류": (150, 80),
}
# 밀키트는 대개 2인분이에요
MEAL_KIT, MEAL_KIT_FOR_TWO_G = "간편조리세트", 600.0
# 제품 전체 무게를 1인분으로 볼 수 있는 가장 큰 무게. 넘으면 무리마다 1회 섭취참고량의 중앙값
PACKAGE_MAX_G = 600.0
PACKAGE_MAX_KCAL = 1000.0
PROCESSED_SERVING: dict[str, float] = {
    "과자류·빵류 또는 떡류": 70,
    "음료류": 200,
    "즉석식품류": 210,
    "식육가공품 및 포장육": 100,
    "조미식품": 15,
    "농산가공식품류": 30,
    "코코아가공품류 또는 초콜릿류": 15,
    "절임류 또는 조림류": 25,
    "면류": 200,
    "수산가공식품류": 50,
    "식용유지류": 5,
    "유가공품류": 80,
    "빙과류": 100,
    "잼류": 20,
    "장류": 10,
    "두부류 또는 묵류": 80,
    "특수영양식품": 40,
    "당류": 10,
}
# 타 먹는 가루는 봉지 무게가 아니라 한 잔 양
POWDER_SERVING: dict[str, float] = {"인스턴트커피": 12, "원두/원두분말": 10, "미숫가루/선식": 40}


def serving_grams(f) -> float:
    """log_foods 한 줄의 1인분 무게. 표의 무게가 1인분으로 말이 안 될 때만 바꿔요."""
    group = f.food_group or ""
    if f.kind == "processed":
        if f.serving_g:
            # 1회 섭취참고량보다 포장이 작은 것(삼각김밥, 컵라면)은 하나를 다 먹어요
            return min(f.serving_g, f.package_g or f.serving_g)
        if f.category in POWDER_SERVING and (f.kcal or 0) > 200:
            return POWDER_SERVING[f.category]
        package = f.package_g or 0
        package_kcal = (f.kcal or 0) * package / 100
        if 0 < package <= PACKAGE_MAX_G and package_kcal <= PACKAGE_MAX_KCAL:
            return package
        return PROCESSED_SERVING.get(group, 100.0)
    grams = f.serving_g or f.package_g or 100.0
    if MEAL_KIT in f.name_ko and grams >= MEAL_KIT_FOR_TWO_G:
        return grams / 2
    if group in DISH_SERVING:
        usual, least = DISH_SERVING[group]
        if grams < least:
            return float(usual)
    return grams


def is_canteen(code: str) -> bool:
    return code.startswith(CANTEEN_CODES)
