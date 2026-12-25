"""규칙 선택기: 역할별 후보에서 가중치를 둔 무작위 선택.

- 끼니 자리마다 후보를 몇 개 뽑고, 그중 무엇을 얼마나 쓸지는 최적화가 정해요.
- 같은 날 같은 메뉴는 안 나와요(최적화 조건). 한 주에 주반찬·한 그릇 요리·국·주식은 한 번,
  반찬은 두 번(SHORT_PLAN_DAYS일 이하 짧은 식단은 한 번), 간식은 세 번까지 골라요
  (`fresh_this_week`). 그 안에서 고를 메뉴가 없을 때만
  2번까지(`under_week_limit`) 넓혀요. 기본 밥(흰쌀밥·현미밥·보리밥)은 횟수 제한이 없어요.
  이미 나온 메뉴는 가중치도 크게 낮춰요 (재료가 겹쳐 장보기 점수가 높아도 반복이 이기지 않게).
- 적은 재료로 다양하게: 산 재료는 다시 쓰되(남은 재료 쓰기), 요리는 다르게 써요.
  눈에 띄는 주재료(combo.feature_foods: 양배추·미역·연어 등, 향신 채소 빼고)가 이번 식단에
  이미 나왔으면, 같은 조리법(combo.cook_style: 양배추볶음 → 돼지고기 양배추볶음)은 크게,
  다른 조리법(양배추쌈 → 양배추된장국)은 아주 조금만 가중치를 낮춰요. 같은 날이어도 요리가
  다르면 괜찮아요. 같은 날 같은 재료·같은 요리는 최적화(combo.day_same_food)가 피해요.
- 짧은 식단은 재료와 조리법이 같은 메뉴(양배추볶음·돼지고기 양배추볶음)를 한 주 횟수
  (fresh_this_week)를 셀 때 같은 메뉴로 쳐요 (`used_count`).
- 같은 메뉴는 MIN_REPEAT_GAP_DAYS일 넘게 띄워서만 다시 골라요 (볶음우동이 저녁·다음 날 점심에
  연달아 나오지 않게). 띄울 메뉴가 없을 때만 넓혀요.
- 주식(staple)은 기본 밥을 훨씬 자주 골라요 (볶음밥·주먹밥보다 "밥 + 반찬"이 집밥다워요).
- 기본 밥은 하루에 한 종류만 써요 (`start_day`): 오늘은 흰쌀밥, 내일은 콩밥처럼 날마다 바꾸고,
  흰쌀밥은 조금 더 자주, 어제와 같은 밥은 덜 골라요.
- 낯선 메뉴(요리 대회 레시피 같은 것, app/familiar.py)는 후보 거르기에서 빠지고, 남은 경우에도
  가중치를 크게 낮춰요.
- 최근(지난 식단)에 나온 메뉴는 가중치를 낮춰요.
- 장보기가 편하게: 이번 주에 이미 고른 메뉴와 재료가 겹치면 가중치를 높이고,
  새로 사야 하는 재료가 많을수록 가중치를 낮춰요 (재료는 장보기 이름으로 세요).
- 남는 재료 쓰기: 고른 메뉴마다 판매 단위(1봉 200g 등)로 산 양과 쓴 양을 따라가요(`stock`).
  남은 재료로 만들 수 있는 양이 많은 메뉴는 가중치를 높이고, 새로 사서 많이 남길 메뉴
  (배추 4g 쓰려고 반 포기 사기)는 낮춰요. 장은 한 주에 한 번(그 주 첫날) 본다고 보고,
  보관 기간(app/shelf_life.py)이 지난 재료는 남은 양으로 치지 않아요. 상하기 쉬운 재료
  (콩나물·상추 등)를 보관 기간이 지난 날에 새로 써야 하는 메뉴는 크게 낮춰요.
  앞 식단에서 남은 재료(`start_stock`)로 시작하면 그 재료를 먼저 써요.
- 끼니 조건(need)이 있으면 그 조건에 맞는 메뉴만 뽑아요: 밀프렙 반복 끼니는 냉동 추천,
  아침은 아침에 맞는 메뉴, 도시락 점심은 싸기 좋은 메뉴.
- 아침은 전날 저녁에 미리 만들어 둘 수 있게: 전날 저녁 메뉴와 재료가 겹치는 메뉴의 가중치를
  크게 높이고, 먹기 직전에 부치거나 굽는 메뉴(전·구이·오믈렛 등)는 낮춰요.
- 점심과 저녁 균형: 한 그릇 요리(덮밥·면 등)는 하루 한 끼까지만 되도록 골라요. 끼니끼리 단백질
  재료가 겹치지 않게 하는 건 최적화(planner/combo.day_clash)가 맡아요.
- 쉬운 요리 위주(prefer_easy)면 보통 메뉴는 가중치를 낮춰 쉬운 메뉴가 훨씬 자주 나와요.
- 목표 방향(goal)이 있으면 그 용도 태그(용도_다이어트 등)가 붙은 메뉴가 더 자주 나와요.
  감량이면 벌크업 메뉴, 벌크업이면 다이어트 메뉴는 덜 나와요. 거르지는 않아요.
- 입맛(taste, planner/taste.py)이 있으면 좋아한 메뉴와 닮은 메뉴가 더 자주,
  별로라고 한 메뉴는 덜 나와요.
  어려운 메뉴는 후보 거르기(candidates.filter_candidates)에서 이미 빠져요.
- 난수 시드는 (user_id, start_date)로 정해 같은 입력이면 같은 결과가 나와요.
"""

import hashlib
import math
import random
import time
from collections import Counter, defaultdict
from collections.abc import Iterable
from datetime import date

from app.cook_effort import EASY, NORMAL
from app.planner.combo import (
    clash,
    cook_style,
    feature_foods,
    food_uses_free,
    key_foods,
    meal_cuisine,
    protein_family,
)
from app.planner.optimizer import Choice
from app.planner.taste import Taste
from app.planner.templates import (
    BREAKFAST_LABEL,
    LUNCH_LABEL,
    MAX_ITEMS_PER_MEAL,
    PLAIN_RICE_TAG,
    PROTEIN_BOOST_TAG,
    STEW_PATTERN,
    Pattern,
    SlotSpec,
    max_dishes,
    patterns_for,
)
from app.planner.types import (
    NEED_BREAKFAST,
    NEED_STEW,
    BuyAmount,
    Dish,
    PlanDay,
    PlanMeal,
    SlotNeeds,
    fits,
    new_shop_keys,
    shop_keys,
)

# 한 주에 같은 메뉴를 넣을 수 있는 횟수의 끝 (고를 메뉴가 모자랄 때, 사용자가 직접 바꿀 때)
MAX_PER_WEEK = 2
# 엔진이 고를 때 역할별 한 주 횟수 (없는 역할은 1번)
FRESH_PER_WEEK = {"side": 2, "snack": 3}
# 이 날 수 이하 식단은 반찬도 한 번만
SHORT_PLAN_DAYS = 3
# 이번 주에 이미 나온 메뉴 (기본 밥 빼고)
REPEAT_WEIGHT = 0.03
# 이번 식단에 이미 나온 주재료(feature_foods)를 다시 쓸 때, 앞서 쓴 한 번마다 곱하는 값
# 같은 조리법으로 또 (양배추볶음 → 돼지고기 양배추볶음)
SAME_STYLE_REUSE_WEIGHT = 0.3
# 다른 조리법으로: 앞서 쓴 횟수(0부터)마다 곱하는 값. 같은 식단 안에서 주재료를 2~3끼에 다른
# 요리로 다시 쓰게 반기고(장보기 효율), 네 번째부터는 낮춰요 (질리지 않게).
# 예전(0.9 고정)에는 3일 묶음에 한 번만 쓰고 마는 주재료가 평균 9가지였어요 (2026-12-22 검수).
REUSE_WEIGHTS = (1.8, 1.2, 0.4)
# 같은 주재료가 combo.food_uses_free번(3일이면 2번) 나왔으면 후보 가중치에 이 값을 곱하고,
# 그 뒤로 한 번마다 최적화 벌점을 더해요. 3일 여섯 끼 중 다섯 끼가 가지였어요 (2026-12-25)
FOOD_OVERUSE_WEIGHT = 0.15
FOOD_REPEAT_COST = 1.5

# 이번 식단에 아직 안 나온 주재료를 새로 들일 때 곱하는 값. 식단에 나온 주재료가
# NEW_FEATURE_FREE + 하루 NEW_FEATURE_PER_DAY가지를 넘으면부터 매겨요 (3일이면 9가지).
# 가자미·황태·우엉·파래처럼 한 번 쓰고 마는 재료가 많던 문제 (2026-12-22 검수).
NEW_FEATURE_WEIGHT = 0.35
NEW_FEATURE_FREE = 3
NEW_FEATURE_PER_DAY = 2
# 후보 중 실제 메뉴는 최적화가 영양으로 골라서 가중치만으로는 재사용이 늘지 않아요.
# 그래서 최적화 목표에도 "이번 식단에 아직 안 나온 주재료 하나 = 이 벌점"을 더해요
# (칼로리가 허용 오차만큼 벗어나는 벌점이 1).
NEW_FEATURE_COST = 0.8
# 같은 단백질 보충 메뉴를 이번 식단에 또 쓸 때 한 번마다 최적화 벌점
BOOST_REPEAT_COST = 0.6
# 주재료 재사용은 반기지만, 같은 단백질 재료(닭·돼지·소…)가 이번 식단에 하루 FAMILY_USES_PER_DAY번
# 꼴(3일이면 2번, 7일이면 5번)보다 많이 나왔으면 FAMILY_OVERUSE_WEIGHT를 곱해요
# (닭가슴살이 하루 세 번씩 나오지 않게). 단백질 목표가 높으면 닭가슴살이 필요해서 한 번만 낮춰요.
FAMILY_USES_PER_DAY = 0.75
FAMILY_OVERUSE_WEIGHT = 0.35
# 넉넉히 나온 단백질 재료를 또 쓸 때마다 최적화 벌점 (칼로리 허용 오차 1 = ±5%)
FAMILY_REPEAT_COST = 1.0
# 닭고기 요리(주반찬·한 그릇·단백질 보충)는 3일에 이만큼까지만. 닭가슴살이 거의 매일 나와서
# 돼지 안심·등심, 소 우둔·부채살로 나눠요 (2026-12-24 사용자 요청)
CHICKEN_PER_3_DAYS = 2
# 벌점 없이 쓸 수 있는 같은 단백질 재료 요리 수: 하루 이만큼 (3일이면 1번)
FAMILY_REPEAT_FREE_PER_DAY = 0.4
# 한 자리 후보를 뽑을 때 이미 뽑은 단백질 재료와 같으면 한 번마다 곱하는 값
SAMPLE_FAMILY_WEIGHT = 0.3
# 같은 메뉴를 다시 고를 수 있는 날 간격 (1일에 먹었으면 3일부터). 기본 밥은 빼요.
MIN_REPEAT_GAP_DAYS = 2
# 아침: 주재료가 전날 저녁 메뉴와 겹치면 가중치 1 + 이 값 배
PREV_DINNER_BONUS = 6.0
# 1인 가구 점심: 전날 저녁 주반찬과 주재료가 같은 다른 요리면 가중치 1 + 이 값 배 (같이 만들어요)
TOGETHER_BONUS = 4.0
# 저녁과 똑같은 요리는 낮춰요 (같은 걸 두 번 먹기보다 같은 재료로 다른 요리)
SAME_AS_DINNER_WEIGHT = 0.3
# 아침: 먹기 직전에 부치거나 굽는 메뉴 (미리 만들어 두기 어려워요)
FRESH_COOK_ENDINGS = ("전", "부침", "구이", "튀김", "오믈렛", "스크램블", "프라이", "스테이크")
FRESH_COOK_WEIGHT = 0.3
# 아침 "밥 + 국 (+ 반찬)" 틀의 가중치 (전날 끓인 국을 데워 먹기 좋아요). 다른 틀은 1이에요.
BREAKFAST_SOUP_PATTERN_WEIGHT = 2.5
# 하루에 한 그릇 요리 끼니가 이미 있으면 다른 끼니에서 한 그릇 요리 틀을 고르는 가중치
SECOND_ONE_DISH_WEIGHT = 0.1
# 낯선 메뉴
UNUSUAL_WEIGHT = 0.1
# 주식 후보 중 기본 밥
PLAIN_RICE_WEIGHT = 6.0
# 그날의 기본 밥 고르기: 흰쌀밥은 조금 더 자주, 어제와 같은 밥은 덜
WHITE_RICE_NAME = "흰쌀밥"
WHITE_RICE_WEIGHT = 1.5
SAME_RICE_AS_YESTERDAY_WEIGHT = 0.2
# 주반찬이 없는 끼니(아침 밥 + 국)의 주식 자리를 기본 밥만으로 채울 확률
# (나머지는 볶음밥·주먹밥·죽도 후보로). 주반찬이 있는 끼니는 언제나 기본 밥만이에요.
PLAIN_RICE_ONLY = 0.8
# 한 그릇 요리 틀(덮밥·면 등)을 고르는 가중치. "밥 + 반찬" 틀은 1이에요.
ONE_DISH_PATTERN_WEIGHT = 0.4
# 1인 가구 점심·저녁 "밥 + 든든한 찌개" 틀의 가중치 (다섯 끼에 한 번쯤)
STEW_PATTERN_WEIGHT = 0.4
RECENT_WEIGHT = 0.15
# 요리 종류별 가중치. 메뉴 목록은 한식이 4분의 3이라 그대로 뽑으면 한식만 나와요.
# 선호 요리 종류를 고르지 않았으면 한식 절반, 양식·중식·일식을 고루 섞이게 해요 (2026-12-22).
CUISINE_WEIGHT = {"korean": 0.4, "western": 1.5, "chinese": 3.0, "japanese": 3.0}
# 바로 앞 식단들의 주재료(feature_foods)가 든 메뉴는 주재료 하나마다 이만큼 곱해요.
# 새 식단을 만들 때마다 같은 재료(양배추·닭가슴살…)로 비슷한 식단이 나오지 않게 해요.
RECENT_FOOD_WEIGHT = 0.4
# 이름으로 정한 메뉴별 가중치. 같은 요리의 두 가지(뭇국 / 소고기 뭇국) 중
# 흔히 먹는 쪽을 더 자주 내요.
# (2026-12-22 사용자 요청: 뭇국보다 소고기 뭇국이 더 자주)
DISH_NAME_WEIGHT = {
    "소고기 뭇국": 3.0,
    "소고기 무국": 3.0,
    "뭇국": 0.3,
}
OVERLAP_BONUS = 1.0
# 남은 재료로 채우는 비율(무게 기준)만큼 가중치에 1 + 이 값 × 비율 배
LEFTOVER_BONUS = 15.0
# 오늘·내일 상하는 남은 재료를 쓰면 더 높여요 (안 먹은 끼니로 남은 재료 먼저)
URGENT_BONUS = 3.0
# 새로 사서 남길 양 1kg마다 가중치에 exp(-이 값) 배
WASTE_PENALTY = 6.0
# 판매 단위가 없는 재료(무게로 사요)는 이만큼씩 산다고 봐요
LOOSE_STEP_G = 50.0
# 보관 기간이 지난 날에 새로 사야 하는 재료 하나마다 곱하는 값 (한 주 장을 한 번에 봐요)
SPOILED_WEIGHT = 0.03
# 장 보는 간격(일)
SHOP_EVERY_DAYS = 7
# 새로 사야 하는 재료 1개마다 가중치에 곱하는 값의 지수 (exp(-1.0) ≈ 0.37)
NEW_FOOD_PENALTY = 1.5
# 쉬운 요리 위주일 때 난이도별 가중치 (쉬움 1, 보통 0.12, 어려움 0.05)
EFFORT_WEIGHT = {EASY: 1.0, NORMAL: 0.12}
# 목표 방향 → 메뉴 용도 태그
GOAL_TAGS = {
    "diet": "용도_다이어트",
    "maintain": "용도_유지",
    "muscle": "용도_근력",
    "bulk": "용도_벌크업",
}
# 목표와 반대 방향 용도 태그
GOAL_OPPOSITE_TAGS = {"diet": "용도_벌크업", "bulk": "용도_다이어트"}
GOAL_WEIGHT = 1.8
GOAL_OPPOSITE_WEIGHT = 0.5
HARD_WEIGHT = 0.05
# 끼니마다 먼저 정하는 나라 (한 끼 안에서는 섞지 않아요, combo.mixed_cuisine). 한식이 절반쯤.
MEAL_CUISINE_WEIGHTS = {"korean": 0.55, "western": 0.17, "japanese": 0.14, "chinese": 0.14}
BREAKFAST_CUISINE_WEIGHTS = {"korean": 0.75, "western": 0.25}
# 끼니 자리마다 최적화에 넘길 후보 메뉴 수
CANDIDATES_PER_CHOICE = 5
# 단백질 보충 자리 후보 수
BOOST_CANDIDATES = 3
# 다 짠 하루에서 메뉴 하나를 바꿔 볼 때의 후보 수 (한 자리만 푸니 많아도 빨라요)
SWAP_CANDIDATES = 12
SWAP_NEW_KEYS = 1
# 최근 식단에 나온 단백질 보충 메뉴를 또 고르면 최적화 벌점 (달걀흰자 스크램블이 사흘에 한 번꼴로
# 나왔어요, 2026-12-24)
BOOST_RECENT_COST = 1.5
# 달걀 요리(반찬·보충 포함)가 이번 식단에 이미 나온 횟수마다 최적화 벌점. 열량·나트륨이 낮아
# 최적화가 좋아해서 사흘 중 이틀 넘게 나왔어요 (2026-12-24)
EGG_REPEAT_COST = 1.0
# 달걀 요리는 3일에 이만큼까지만 후보로 내놓아요 (목표를 못 맞추면 풀어요)
EGGS_PER_3_DAYS = 1
# 채소 반찬: 1인분에 채소가 이만큼(g) 이상. 곁반찬 후보에 적어도 MIN_VEG_SIDES개는 넣어요.
VEG_SIDE_G = 50.0
MIN_VEG_SIDES = 2
# 최근 식단의 주반찬에서 한 단백질 재료(돼지 등)가 차지한 비율이 RECENT_FAMILY_EVEN을 넘은
# 만큼 덜 골라요: 가중치는 exp(-RECENT_FAMILY_DECAY × 넘은 비율), 최적화 벌점은
# RECENT_FAMILY_COST × 넘은 비율. 식단이 바뀌어도 고기 종류가 돌아가게 해요.
RECENT_FAMILY_EVEN = 0.15
RECENT_FAMILY_DECAY = 4.0
RECENT_FAMILY_COST = 4.0
# 이번 주에 아직 안 나온 메뉴가 이만큼 있으면 이미 나온 메뉴는 후보에 넣지 않아요
MIN_FRESH_CANDIDATES = 2


def _cuisine_ok(dish: Dish, cuisine: str | None) -> bool:
    """끼니의 나라에 맞는 메뉴인지 (기본 밥·간식처럼 어디에나 어울리는 메뉴는 늘 맞아요)."""
    if cuisine is None:
        return True
    c = meal_cuisine(dish)
    return c is None or c == cuisine


def under_week_limit(dish: Dish, count: int) -> bool:
    """이번 주에 한 번 더 넣어도 되는지(넓은 기준). 기본 밥은 매일 먹으니 제한이 없어요."""
    return count < MAX_PER_WEEK or PLAIN_RICE_TAG in dish.tags


def _protein_dish_family(dish: Dish) -> str | None:
    """주반찬·한 그릇 요리·단백질 보충 메뉴의 단백질 재료 종류 (반찬은 세지 않아요)."""
    if dish.slot_role in ("main", "one_dish") or PROTEIN_BOOST_TAG in dish.tags:
        return protein_family(dish)
    return None


# 마시는 단백질 보충(프로틴 음료 등)은 식사 반찬처럼 넣지 않고 간식 끼니에만 둬요.
# 식사에 모자란 단백질은 간식 권고로 안내해요 (2026-12-24)
DRINK_WORDS = ("음료", "쉐이크", "셰이크")


# 식사 끼니에 얹는 단백질 보충은 달걀·두부·유제품만 (고기·생선은 그 끼니 주반찬 하나로)
MEAL_BOOST_FAMILIES = ("egg", "tofu", None)


def is_drink(dish: Dish) -> bool:
    return any(w in dish.name for w in DRINK_WORDS)


def light_boost(dish: Dish) -> bool:
    """보통 음식 보충(삶은 달걀, 두부, 요거트 등): 음료도 고기·생선도 아니에요."""
    return not is_drink(dish) and protein_family(dish) in MEAL_BOOST_FAMILIES


# 목표 방향별 간식 끼니의 단백질 보충 (건강한 식단을 다양하게 주는 앱, 2026-12-24)
# 근육 늘리기: 모두 (프로틴 음료 포함) · 유지: 보통 음식만
# 그 밖(감량·벌크업·숫자 직접 입력): 음료만 빼요
BOOST_ALL_GOALS = ("muscle",)
BOOST_LIGHT_GOALS = ("maintain",)


# 식단 하나에서 흠을 고치는 데 쓰는 시간 (초)
POLISH_S = 15.0
# 근육 늘리기에만 권하는 보충 메뉴: 달걀흰자 500g을 따로 사서 150g만 쓰게 돼요 (식단 열에 넷꼴로
# 나왔어요, 2026-12-25)
GYM_FOOD_WORDS = ("흰자",)
# 밥 먹는 점심·저녁에는 안 얹는 보충 메뉴
NOT_WITH_RICE_WORDS = ("요거트",)


def _few_new(dish: Dish, have: set[str]) -> bool:
    """이미 사는 재료(have)로 거의 만들 수 있는 메뉴."""
    return sum(k not in have for k in new_shop_keys(dish)) <= SWAP_NEW_KEYS


def snack_ok(dish: Dish) -> bool:
    """간식 끼니에 놓아도 되는 단백질 보충 메뉴: 간식 메뉴만. 멸치볶음·계란 장조림·두부 구이 같은
    밥반찬은 밥이 없는 간식에 어색해요 (2026-12-25)."""
    return dish.slot_role == "snack"


def boost_ok(dish: Dish, label: str, goal: str | None = None, last: bool = False) -> bool:
    """이 끼니에 넣어도 되는 단백질 보충 메뉴인지.

    식사 끼니는 언제나 보통 음식만 (고기·생선은 그 끼니 주반찬 하나로).
    간식 끼니는 목표 방향에 따라요. last(보통 메뉴로 목표를 못 맞춘 날)면 달걀흰자·요거트도 돼요:
    단백질이 열량의 30%인 목표는 이 둘을 빼면 단백질이 모자란 날이 늘었어요 (2026-12-25).
    """
    if label.endswith("간식") and not snack_ok(dish):
        return False
    if not last and goal not in BOOST_ALL_GOALS and any(w in dish.name for w in GYM_FOOD_WORDS):
        return False
    if (
        not last
        and label in (LUNCH_LABEL, "저녁")
        and any(w in dish.name for w in NOT_WITH_RICE_WORDS)
    ):
        return False
    if not label.endswith("간식") or goal in BOOST_LIGHT_GOALS:
        return light_boost(dish)
    return goal in BOOST_ALL_GOALS or not is_drink(dish)


# 단백질 보충 후보로 같이 내놓는 보통 반찬: 달걀·두부 등이고 단백질이 넉넉하면서 열량이 낮은 것
BOOST_SIDE_MIN_PROTEIN_G = 9.0
BOOST_SIDE_MAX_KCAL = 220.0


def veg_sides(dishes: Iterable[Dish]) -> list[Dish]:
    """채소 반찬만 (RulePicker.veg_pool)."""
    return [d for d in dishes if d.slot_role == "side" and d.veg_g >= VEG_SIDE_G]


def is_boost(dish: Dish) -> bool:
    """단백질을 채우려고 더할 수 있는 메뉴. 보충 태그가 붙은 메뉴는 몇 가지뿐이라 식단마다
    달걀흰자 스크램블이 나왔어요. 두부·달걀·콩 반찬도 같이 후보로 둬요 (2026-12-24)."""
    if PROTEIN_BOOST_TAG in dish.tags:
        return True
    n = dish.per_serving
    return (
        dish.slot_role == "side"
        and light_boost(dish)
        and n.protein >= BOOST_SIDE_MIN_PROTEIN_G
        and n.kcal <= BOOST_SIDE_MAX_KCAL
    )


def fresh_this_week(dish: Dish, count: int, days: int = 7) -> bool:
    """엔진이 고를 때의 한 주 기준: 주반찬·한 그릇 요리·국은 한 번, 반찬은 두 번, 간식은 세 번.

    days(식단 날 수)가 SHORT_PLAN_DAYS 이하면 반찬도 한 번이에요 (3일 식단에 같은 반찬 두 번은
    많아요).
    """
    if PLAIN_RICE_TAG in dish.tags:
        return True
    limit = FRESH_PER_WEEK.get(dish.slot_role, 1)
    if days <= SHORT_PLAN_DAYS and dish.slot_role == "side":
        limit = 1
    return count < limit


def seed_for(user_id: object, start_date: date) -> int:
    digest = hashlib.sha256(f"{user_id}:{start_date.isoformat()}".encode()).digest()
    return int.from_bytes(digest[:8], "big")


class RulePicker:
    def __init__(
        self,
        candidates_by_role: dict[str, list[Dish]],
        rng: random.Random,
        recent_ids: Iterable[int] = (),
        week_foods: Iterable = (),
        prefer_easy: bool = False,
        goal: str | None = None,
        taste: Taste | None = None,
        start_stock: dict[str, list[tuple[int, float]]] | None = None,
        days: int = 7,
        solo: bool = False,
        recent_pool: Iterable[Dish] | None = None,
    ) -> None:
        self.by_role = candidates_by_role
        # 최근 메뉴의 재료를 찾아볼 메뉴 전체 (장바구니로 좁힌 후보만 보면 놓쳐요)
        known = (
            list(recent_pool)
            if recent_pool is not None
            else [d for dishes in candidates_by_role.values() for d in dishes]
        )
        # 1인 가구 식단: 한 끼 구성을 줄여요 (templates.SOLO_MEAL_PATTERNS)
        self.solo = solo
        # 장바구니로 좁히기 전 채소 반찬 전체. 끼니와 같은 나라의 채소 반찬이 장바구니에 없을 때만
        # 여기서 골라요 (양식·일식 끼니에 채소가 하나도 없었어요, 2026-12-25)
        self.veg_pool: list[Dish] = []
        # 다 짠 하루에서 한두 메뉴를 바꿔 볼 때 보는 메뉴 (장바구니로 좁히기 전 전체)
        self.swap_pool: dict[str, list[Dish]] = {}
        # 식단 날 수 (짧은 식단은 반찬도 한 번만, fresh_this_week)
        self.days = days
        self.rng = rng
        # 이 시각이 지나면 흠을 고치려고 하루를 더 짜 보지 않아요 (week.build_day). 느린 서버에서
        # 식단 만들기가 한없이 길어지지 않게 해요
        self.polish_until = time.monotonic() + POLISH_S
        self.recent = set(recent_ids)
        # 오늘 끼니마다 정한 나라 (끼니 번호 → 나라). 메뉴를 더 넣을 때도 같은 나라로 해요.
        self.meal_cuisines: dict[int, str | None] = {}
        self.recent_foods: set[str] = {
            f for d in known if d.id in self.recent for f in feature_foods(d)
        }
        recent_families = Counter(
            family
            for d in known
            if d.id in self.recent and d.slot_role in ("main", "one_dish")
            if (family := protein_family(d)) is not None
        )
        n_recent = sum(recent_families.values())
        # 최근 식단에 많이 나온 단백질 재료 → 고른 비율을 넘은 만큼
        self.recent_family_over: dict[str, float] = {
            f: c / n_recent - RECENT_FAMILY_EVEN
            for f, c in recent_families.items()
            if c / n_recent > RECENT_FAMILY_EVEN
        }
        self.week_counts: Counter[int] = Counter()
        # 이번 식단에 나온 주재료(feature_foods) → 그 재료로 만든 요리의 조리법들
        self.food_uses: dict[str, list[str]] = defaultdict(list)
        self.family_counts: Counter[str] = Counter()
        self.egg_count = 0
        # 단백질 재료를 고르게 나눠 뽑을지 (week.plan_days가 다시 시도할 때 꺼요)
        self.spread_families = True
        # (주재료, 조리법) 횟수. 양배추볶음·돼지고기 양배추볶음처럼 재료와 조리법이 같으면
        # 이름이 달라도 같은 요리로 세요 (used_count)
        self.food_style_counts: Counter[tuple[str, str]] = Counter()
        # 메뉴 id → 먹은 날들 (식단 첫날이 0)
        self.dish_days: dict[int, list[int]] = defaultdict(list)
        # 이번 주에 살 재료 (장보기 이름). 바꾸기에서는 그 주의 다른 메뉴 재료로 미리 채워요.
        self.week_foods: set = set(week_foods)
        # 산 재료 중 아직 안 쓴 양: 장보기 이름 → [(쓸 수 있는 마지막 날, g), ...]
        # 날은 이 식단 첫날이 0이에요. start_stock은 앞 식단에서 남은 재료예요.
        self.stock: dict[str, list[list[float]]] = defaultdict(list)
        for key, batches in (start_stock or {}).items():
            self.stock[key] = [[float(last), g] for last, g in batches if g > 0]
        self.week_foods |= {k for k, b in self.stock.items() if b}
        # 오늘이 이 식단의 몇째 날인지 (start_day마다 하루씩)
        self.day = -1
        self.prefer_easy = prefer_easy
        self.goal = goal
        self.goal_tag = GOAL_TAGS.get(goal or "")
        self.goal_opposite_tag = GOAL_OPPOSITE_TAGS.get(goal or "")
        self.taste = taste
        # 전날 저녁 메뉴의 주재료. 아침은 이 재료로 미리 만들어 둘 수 있는 메뉴를 골라요.
        self.prev_dinner_foods: frozenset[str] = frozenset()
        # 1인 가구: 전날 저녁 주반찬의 주재료와 메뉴. 다음 날 점심은 저녁 만들 때 같이 만들 수
        # 있게 같은 주재료의 다른 요리를 골라요 (닭가슴살 구이 저녁 → 닭가슴살 덮밥 도시락)
        self.together_foods: frozenset[str] = frozenset()
        self.together_ids: frozenset[int] = frozenset()
        # 지금 고르는 끼니가 "저녁과 같이 만드는" 점심인지 (propose_meal이 잠깐 켜요)
        self.cooking_together = False
        # 오늘 닭고기 후보를 내놓은 끼니들과, 지금 후보를 뽑는 끼니 (닭고기 횟수 제한)
        self.chicken_meals: set[int] = set()
        # 오늘 "밥 + 든든한 찌개" 틀로 고른 끼니들
        self.stew_meals: set[int] = set()
        self.meal_at: int | None = None
        # 오늘 먹을 기본 밥 (start_day가 정해요). 없으면 끼니마다 기본 밥 후보에서 골라요.
        self.day_rice: Dish | None = None
        self.rice_days: Counter[int] = Counter()

    def start_day(self, rice: Dish | None = None) -> Dish | None:
        """하루를 시작할 때 그날의 기본 밥 하나를 정해요. 이날 주식 자리의 기본 밥은 이것만 써요.

        rice를 주면(고정한 끼니·AI가 고른 밥) 그걸 쓰고, 없으면 쓸 수 있는 기본 밥 중에서 골라요.
        이번 주에 덜 나온 밥일수록, 흰쌀밥은 조금 더, 어제와 같은 밥은 덜 골라요.
        """
        self.day += 1
        yesterday = self.day_rice
        if rice is None:
            pool = [d for d in self.by_role.get("staple", []) if PLAIN_RICE_TAG in d.tags]
            if pool:
                weights = [
                    (WHITE_RICE_WEIGHT if d.name == WHITE_RICE_NAME else 1.0)
                    * (SAME_RICE_AS_YESTERDAY_WEIGHT if yesterday and d.id == yesterday.id else 1)
                    / (1 + self.rice_days[d.id])
                    for d in pool
                ]
                rice = self.rng.choices(pool, weights=weights, k=1)[0]
        self.day_rice = rice
        if rice is not None:
            self.rice_days[rice.id] += 1
        return rice

    # ── 하루 제안 ────────────────────────────────────────────────────

    def usable_patterns(
        self, kind: str, need: frozenset[str] = frozenset(), cuisine: str | None = None
    ) -> list[Pattern]:
        """꼭 들어가야 하는 역할마다 이번 주에 아직 쓸 수 있는 메뉴가 있는 끼니 틀만 골라요.

        cuisine이 있으면 그 나라 메뉴(또는 어디에나 어울리는 메뉴)로 채울 수 있는 틀만이에요.
        """
        return [
            p
            for p in patterns_for(kind, self.solo)
            if all(
                lo == 0 or self._available(role, self._role_need(role, need, kind), cuisine)
                for role, lo, _ in p
            )
            # 양식 끼니는 "밥 + 수프" 틀을 쓰지 않아요 (밥과 양식 수프는 어색해요)
            and not (cuisine == "western" and any(r == "soup" and lo > 0 for r, lo, _ in p))
        ]

    def pick_cuisine(self, kind: str, need: frozenset[str]) -> str | None:
        """이 끼니의 나라. 쓸 수 있는 끼니 틀이 있는 나라 중에서 가중치로 골라요."""
        if kind == "snack":
            return None
        weights = BREAKFAST_CUISINE_WEIGHTS if kind == "breakfast" else MEAL_CUISINE_WEIGHTS
        options = [c for c in weights if self.usable_patterns(kind, need, c)]
        if not options:
            return None
        w = [weights[c] for c in options]
        if self.taste is not None:
            w = [x * self.taste.cuisine_weight(c) for x, c in zip(w, options, strict=True)]
        return self.rng.choices(options, weights=w, k=1)[0]

    def note_day(self, meals: list[PlanMeal]) -> None:
        """하루가 정해지면 그날 저녁 재료를 기억해요. 다음 날 아침을 고를 때 써요."""
        dinner = next((m for m in meals if m.label == "저녁"), None)
        if dinner is None:
            main_meals = [m for m in meals if not m.label.endswith("간식")]
            dinner = main_meals[-1] if main_meals else None
        self.prev_dinner_foods = frozenset(
            f for item in (dinner.items if dinner else []) for f in key_foods(item.dish)
        )
        mains = [
            i.dish
            for i in (dinner.items if dinner else [])
            if i.dish.slot_role in ("main", "one_dish") and PLAIN_RICE_TAG not in i.dish.tags
        ]
        self.together_foods = frozenset(f for d in mains for f in feature_foods(d) | key_foods(d))
        self.together_ids = frozenset(d.id for d in mains)

    def _role_need(self, role: str, need: frozenset[str], kind: str) -> frozenset[str]:
        """자리 조건: 1인 가구 점심·저녁의 국은 밥과 먹으면 한 끼가 되는 든든한 찌개만."""
        return need | {NEED_STEW} if self.solo and kind == "meal" and role == "soup" else need

    def _available(
        self, role: str, need: frozenset[str] = frozenset(), cuisine: str | None = None
    ) -> bool:
        return any(
            under_week_limit(d, self.week_counts[d.id])
            and fits(d, need)
            and _cuisine_ok(d, cuisine)
            for d in self.by_role.get(role, [])
        )

    def propose_day(
        self, specs: tuple[SlotSpec, ...], needs: SlotNeeds | None = None
    ) -> tuple[list[PlanMeal], list[Choice]]:
        """빈 끼니들과, 끼니 자리마다 후보 메뉴 몇 개를 만들어요. 최적화가 그중에서 골라요."""
        self.chicken_meals = set()
        meals = [
            PlanMeal(i, spec.label, spec.kcal_share, max_dishes=max_dishes(self.solo))
            for i, spec in enumerate(specs)
        ]
        choices: list[Choice] = []
        one_dish_meals = 0
        for i, spec in enumerate(specs):
            meal = self.propose_meal(
                spec, i, (needs or {}).get(i, frozenset()), avoid_one_dish=one_dish_meals > 0
            )
            if spec.kind != "snack" and any(
                d.slot_role == "one_dish" for c in meal for d in c.candidates
            ):
                one_dish_meals += 1
            choices += meal
        return meals, choices

    def propose_meal(
        self,
        spec: SlotSpec,
        meal_index: int,
        need: frozenset[str] = frozenset(),
        avoid_one_dish: bool = False,
    ) -> list[Choice]:
        """끼니 하나의 자리별 후보. AI가 고른 끼니가 검사에 걸렸을 때도 이걸로 다시 채워요.

        avoid_one_dish: 이날 다른 끼니가 이미 한 그릇 요리라 이 끼니는 되도록 "밥 + 반찬"으로 해요.
        """
        self.cooking_together = (
            self.solo and spec.label == LUNCH_LABEL and bool(self.together_foods)
        )
        self.meal_at = meal_index
        try:
            return self._propose_meal(spec, meal_index, need, avoid_one_dish)
        finally:
            self.cooking_together = False
            self.meal_at = None

    def _propose_meal(
        self,
        spec: SlotSpec,
        meal_index: int,
        need: frozenset[str],
        avoid_one_dish: bool,
    ) -> list[Choice]:
        cuisine = self.pick_cuisine(spec.kind, need)
        self.meal_cuisines[meal_index] = cuisine
        patterns = self.usable_patterns(spec.kind, need, cuisine)
        if not patterns:
            return []
        choices: list[Choice] = []
        one_dish_w = ONE_DISH_PATTERN_WEIGHT * (SECOND_ONE_DISH_WEIGHT if avoid_one_dish else 1)
        weights = [
            one_dish_w
            if _is_one_dish(p)
            else BREAKFAST_SOUP_PATTERN_WEIGHT
            if spec.kind == "breakfast" and any(r == "soup" for r, _, _ in p)
            else STEW_PATTERN_WEIGHT
            if p == STEW_PATTERN
            else 1.0
            for p in patterns
        ]
        pattern = self.rng.choices(patterns, weights=weights, k=1)[0]
        self.stew_meals.discard(meal_index)
        if spec.kind == "meal" and pattern == STEW_PATTERN:
            self.stew_meals.add(meal_index)
        for role, lo, hi in pattern:
            for n in range(hi):
                cands = self.sample_role(role, self._role_need(role, need, spec.kind), cuisine)
                # 고기·생선 반찬과 같이 먹는 주식은 기본 밥만 (볶음밥 + 고기 반찬은 어색해요)
                with_main = any(r == "main" for r, _, _ in pattern) or meal_index in self.stew_meals
                if role == "staple":
                    rice_only = with_main or self.rng.random() < PLAIN_RICE_ONLY
                    cands = self._staple_candidates(cands, need, rice_only)
                if cands:
                    self.note_chicken(meal_index, cands)
                    choices.append(Choice(meal_index, cands, n < lo, self.costs_for(cands)))
        return choices

    def _staple_candidates(
        self, cands: list[Dish], need: frozenset[str], rice_only: bool
    ) -> list[Dish]:
        """주식 후보: 기본 밥은 그날의 밥(day_rice)만. rice_only면 기본 밥만 (볶음밥·죽 빼고)."""
        rice = self.day_rice if self.day_rice is not None and fits(self.day_rice, need) else None
        if rice_only:
            if rice is not None:
                return [rice]
            return [d for d in cands if PLAIN_RICE_TAG in d.tags] or cands
        if rice is None:
            return cands
        return [d for d in cands if PLAIN_RICE_TAG not in d.tags] + [rice]

    def extra_choices(
        self,
        meals: list[PlanMeal],
        skip: Iterable[int] = (),
        needs: SlotNeeds | None = None,
        with_boost: bool = True,
        with_breakfast: bool = False,
    ) -> list[Choice]:
        """메뉴 하나 더: 1인분으로만 넣어서 목표에 모자라면, 식사 끼니마다 같은 나라의
        반찬·주반찬과 단백질 보충 메뉴 후보를 선택 자리로 더 둬요."""
        skipped = set(skip)
        boost = self.sample_boost()
        out = []
        for m in meals:
            # 아침은 가볍게 (밥 + 1~2가지): 다른 끼니로 못 맞출 때(with_breakfast)만 더 얹어요
            if m.slot_index in skipped or m.label.endswith("간식"):
                continue
            if m.label == BREAKFAST_LABEL and not with_breakfast:
                continue
            need = (needs or {}).get(m.slot_index, frozenset())
            cuisine = self.meal_cuisines.get(m.slot_index)
            self.meal_at = m.slot_index
            # 찌개 끼니에는 주반찬을 더 얹지 않아요 (만드는 가짓수를 그대로)
            for role in ("side",) if m.slot_index in self.stew_meals else ("side", "main"):
                cands = self.sample_role(role, need, cuisine)
                if cands:
                    self.note_chicken(m.slot_index, cands)
                    out.append(Choice(m.slot_index, cands, False, self.costs_for(cands)))
            pool = (
                [d for d in boost if fits(d, need) and self.boost_fits(d, m.label)]
                if with_boost
                else []
            )
            self.meal_at = None
            if pool:
                self.note_chicken(m.slot_index, pool)
                out.append(Choice(m.slot_index, pool, False, self.costs_for(pool)))
        return out

    def boost_choices(
        self,
        meals: list[PlanMeal],
        skip: Iterable[int] = (),
        needs: SlotNeeds | None = None,
        with_breakfast: bool = False,
        k: int = BOOST_CANDIDATES,
    ) -> list[Choice]:
        """단백질 보충 자리: 간식 끼니(없으면 식사 끼니마다)에 단백질 보충 메뉴 후보를 하나씩 둬요.

        skip(고정한 끼니)에는 더하지 않고, 끼니 조건(needs)이 있으면 맞는 메뉴만 더해요.
        """
        # 다 내놓으면 최적화가 단백질이 가장 많은 닭가슴살만 골라 식단마다 닭가슴살이 나와요.
        # 가중치(최근 메뉴는 낮게)로 몇 개만 뽑아 내놓아요.
        skipped = set(skip)
        # 아침에는 단백질 보충을 얹지 않아요 (아침 한 끼에 단백질이 몰렸어요).
        # 다른 끼니로 못 맞출 때(with_breakfast)만 아침에도 둬요.
        open_meals = [
            m
            for m in meals
            if m.slot_index not in skipped and (with_breakfast or m.label != BREAKFAST_LABEL)
        ]
        snacks = [m for m in open_meals if m.label.endswith("간식")]
        dinners = [m for m in open_meals if m.label == "저녁"]
        out = []
        # 간식이 없으면 저녁부터 모든 식사 끼니에 둘 수 있어요 (메뉴는 1인분으로만 넣어서
        # 단백질을 많이 먹는 목표는 보충이 한 끼로는 모자라요)
        rest = [m for m in open_meals if m not in dinners]
        cands = self.sample_boost(k=k, snack=bool(snacks))
        for m in snacks or (dinners + rest) or open_meals[-1:]:
            need = (needs or {}).get(m.slot_index, frozenset())
            self.meal_at = m.slot_index
            pool = [d for d in cands if fits(d, need) and self.boost_fits(d, m.label)]
            self.meal_at = None
            if pool:
                self.note_chicken(m.slot_index, pool)
                out.append(Choice(m.slot_index, pool, False, self.costs_for(pool)))
        return out

    def sample_role(self, role: str, need: frozenset[str], cuisine: str | None) -> list[Dish]:
        """끼니 자리 후보. 곁반찬 자리에는 채소 반찬이 MIN_VEG_SIDES개 이상 들어가게 해요
        (고기·달걀 반찬만 후보로 나오면 최적화가 채소를 고를 수 없어요)."""
        cands = self.sample(role, need=need, cuisine=cuisine)
        if role != "side":
            return cands
        lack = MIN_VEG_SIDES - sum(d.veg_g >= VEG_SIDE_G for d in cands)
        if lack > 0:
            taken = {d.id for d in cands}
            veg = self.sample(role, need=need, cuisine=cuisine, min_veg_g=VEG_SIDE_G)
            cands += [d for d in veg if d.id not in taken][:lack]
            if self.veg_pool and not any(d.veg_g >= VEG_SIDE_G for d in cands):
                cands += self.sample(
                    role, MIN_VEG_SIDES, need, cuisine, VEG_SIDE_G, pool=self.veg_pool
                )
        return cands

    def veg_choices(self, day: PlanDay, needs: SlotNeeds | None = None) -> list[Choice]:
        """다 짠 하루에서 채소가 거의 없는 점심·저녁에 더할 채소 반찬 후보 (고정한 끼니는 빼요)."""
        used = {i.dish.id for m in day.meals for i in m.items}
        today = Counter(f for m in day.meals for i in m.items for f in feature_foods(i.dish))
        out = []
        for m in day.meals:
            dishes = [i.dish for i in m.items]
            if (
                not dishes
                or m.label == BREAKFAST_LABEL
                or m.label.endswith("간식")
                or any(i.fixed for i in m.items)
                or len(dishes) >= MAX_ITEMS_PER_MEAL
                or sum(d.veg_g for d in dishes) >= VEG_SIDE_G
            ):
                continue
            cuisine = next((c for d in dishes if (c := meal_cuisine(d))), None)
            need = (needs or {}).get(m.slot_index, frozenset())
            cands = [
                d
                for d in self.sample_role("side", need, cuisine)
                if d.veg_g >= VEG_SIDE_G
                and d.id not in used
                and not any(clash(d, o) for o in dishes)
            ]
            # 오늘 안 쓴 채소, 이번 식단에 덜 나온 채소부터
            fresh = [d for d in cands if not self.food_over(d, today)]
            cands = [d for d in fresh if not feature_foods(d) & today.keys()] or fresh or cands
            if cands:
                out.append(Choice(m.slot_index, cands, False, self.costs_for(cands)))
        return out

    def swap_candidates(
        self, dish: Dish, meal: PlanMeal, need: frozenset[str], today: list[Dish]
    ) -> list[Dish]:
        """다 짠 하루에서 이 메뉴 자리에 바꿔 넣을 후보 (planner/polish.py). today: 오늘 메뉴.

        장바구니 안에는 한 자리에 맞는 메뉴가 한두 개뿐일 때가 많아서, 모든 메뉴(swap_pool)에서
        새로 살 재료가 SWAP_NEW_KEYS개까지인 메뉴도 봐요 (흠 점수가 새 재료를 값으로 쳐요).
        """
        self.meal_at = meal.slot_index
        have = self.week_foods | {k for d in today if d is not dish for k in shop_keys(d)}
        try:
            if PROTEIN_BOOST_TAG in dish.tags:
                cands = [
                    d
                    for d in self.sample_boost(SWAP_CANDIDATES)
                    if fits(d, need) and self.boost_fits(d, meal.label)
                ]
                # 보충 메뉴 대신 보통 반찬으로 목표가 맞으면 그쪽이 나아요
                role = "side"
            else:
                cands, role = [], dish.slot_role
            kind = "breakfast" if meal.label == BREAKFAST_LABEL else "meal"
            role_need = self._role_need(role, need, kind)
            cuisine = self.meal_cuisines.get(meal.slot_index)
            near = [d for d in self.swap_pool.get(role, []) if _few_new(d, have)]
            for pool in (None, near):
                cands += self.sample(role, SWAP_CANDIDATES, role_need, cuisine, pool=pool)
                if role == "side":
                    cands += self.sample(
                        role, SWAP_CANDIDATES // 2, role_need, cuisine, VEG_SIDE_G, pool
                    )
        finally:
            self.meal_at = None
        used = {d.id for d in today}
        return list({d.id: d for d in cands if d.id not in used}.values())

    def sample(
        self,
        role: str,
        k: int = CANDIDATES_PER_CHOICE,
        need: frozenset[str] = frozenset(),
        cuisine: str | None = None,
        min_veg_g: float = 0.0,
        pool: list[Dish] | None = None,
    ) -> list[Dish]:
        """후보 k개. 이번 주 기준(fresh_this_week)에 맞는 메뉴가 모자라면 넓은 기준으로 채워요.

        새 메뉴가 MIN_FRESH_CANDIDATES개도 안 될 때만 넓혀요. 넓힐 때는 이번 식단에 아직 안 나온
        메뉴(재료·조리법이 비슷해서 빠진 것), 며칠 띄운 메뉴(spaced), 가까운 날 메뉴 순서예요.
        안 나온 메뉴가 하나라도 있으면 이미 나온 메뉴는 섞지 않아요 (사흘 안에 같은 메인이
        두 번 나왔어요, 2026-12-24).
        """
        dishes = [
            d
            for d in (self.by_role.get(role, []) if pool is None else pool)
            if fits(d, need)
            and _cuisine_ok(d, cuisine)
            and self.chicken_ok(d)
            and self.egg_ok(d)
            and d.veg_g >= min_veg_g
        ]
        fresh = [
            d
            for d in dishes
            if fresh_this_week(d, self.used_count(d), self.days) and self.spaced(d)
        ]
        # 주재료가 이번 식단에 넉넉히 나온 메뉴는 다른 후보가 모자랄 때만 섞어요
        out = self._weighted_sample([d for d in fresh if self.food_ok(d)], k, need)
        fresh_ids = {d.id for d in fresh}
        steps = (
            (min(k, MIN_FRESH_CANDIDATES), lambda d: d.id in fresh_ids),
            (min(k, MIN_FRESH_CANDIDATES), lambda d: not self.week_counts[d.id]),
            (1, self.spaced),
            (1, lambda d: True),
        )
        for enough, ok in steps:
            # 후보가 넉넉하면 이미 나온 메뉴는 섞지 않아요
            # (k개를 채우려고 섞으면 최적화가 이미 나온 반찬을 또 골라요)
            if len(out) >= enough:
                break
            taken = {d.id for d in out}
            more = [
                d
                for d in dishes
                if d.id not in taken and under_week_limit(d, self.week_counts[d.id]) and ok(d)
            ]
            out += self._weighted_sample(more, k - len(out), need)
        return out

    def sample_boost(self, k: int = CANDIDATES_PER_CHOICE, snack: bool = False) -> list[Dish]:
        """단백질 보충 후보. 이번 식단에 이미 나온 메뉴는 모자랄 때만 다시 써요.

        snack이면 간식 끼니에 놓을 수 있는 것만 뽑아요.
        """
        pool = [
            d
            for ds in self.by_role.values()
            for d in ds
            if is_boost(d)
            and (not snack or snack_ok(d))
            and under_week_limit(d, self.week_counts[d.id])
            and self.chicken_ok(d)
            and self.egg_ok(d)
        ]
        fresh = [d for d in pool if not self.week_counts[d.id]]
        if len(fresh) >= k and self.spread_families:
            pool = fresh
        return self._weighted_sample(pool, k)

    def _weighted_sample(
        self, pool: list[Dish], k: int, need: frozenset[str] = frozenset()
    ) -> list[Dish]:
        """가중치를 둔 비복원 추출. 후보 안에서 단백질 재료가 겹치면 낮춰서 닭 요리만 다섯 개 같은
        후보가 되지 않게 해요 (그래야 최적화가 하루 안 같은 단백질을 피할 수 있어요)."""
        pool = list(pool)
        out: list[Dish] = []
        breakfast = NEED_BREAKFAST in need
        base = [self.weight(d, breakfast=breakfast) for d in pool]
        families = [_protein_dish_family(d) if self.spread_families else None for d in pool]
        seen: Counter[str] = Counter()
        while pool and len(out) < k:
            weights = [
                w * (SAMPLE_FAMILY_WEIGHT ** seen[f] if f else 1.0)
                for w, f in zip(base, families, strict=True)
            ]
            if not any(weights):
                weights = base
            pick = self.rng.choices(range(len(pool)), weights=weights, k=1)[0]
            out.append(pool.pop(pick))
            base.pop(pick)
            family = families.pop(pick)
            if family:
                seen[family] += 1
        return out

    def boost_fits(self, dish: Dish, label: str) -> bool:
        # spread_families를 풀 때(week.build_day의 뒤쪽 시도)는 목표가 먼저예요
        last = not self.spread_families
        return boost_ok(dish, label, self.goal, last) and self.chicken_ok(dish)

    def chicken_left(self) -> int:
        """이번 식단에 닭고기 요리를 더 내놓을 수 있는 끼니 수 (오늘 후보를 내놓은 끼니도 빼요)."""
        limit = max(1, round(CHICKEN_PER_3_DAYS * self.days / 3))
        return limit - self.family_counts["chicken"] - len(self.chicken_meals)

    def chicken_ok(self, dish: Dish) -> bool:
        """닭고기 요리를 후보로 낼 수 있는지. 이미 닭고기 후보를 낸 끼니에는 더 내도 돼요."""
        if _protein_dish_family(dish) != "chicken":
            return True
        return self.meal_at in self.chicken_meals or self.chicken_left() > 0

    def egg_ok(self, dish: Dish) -> bool:
        """달걀 요리를 후보로 낼 수 있는지. 목표를 못 맞춰 다시 시도할 때는 언제나 돼요."""
        if not self.spread_families or protein_family(dish) != "egg":
            return True
        return self.egg_count < max(1, round(EGGS_PER_3_DAYS * self.days / 3))

    def food_ok(self, dish: Dish) -> bool:
        """주재료가 질리지 않을 만큼만 나왔는지. 목표를 못 맞춰 다시 시도할 때는 단백질 재료 메뉴는
        언제나 돼요 (채소·멸치 반찬은 다른 재료로도 목표를 맞출 수 있어요)."""
        if not self.spread_families and protein_family(dish) is not None:
            return True
        return not self.food_over(dish)

    def note_chicken(self, meal_index: int, dishes: Iterable[Dish]) -> None:
        if any(_protein_dish_family(d) == "chicken" for d in dishes):
            self.chicken_meals.add(meal_index)

    def commit_day(self, meals: list[PlanMeal]) -> None:
        """최적화가 고른 메뉴를 이번 주 사용 횟수·재료·남은 양에 반영해요."""
        for meal in meals:
            for item in meal.items:
                self.commit_dishes([item.dish], item.portion)

    def commit_dishes(
        self, dishes: Iterable[Dish], portion: float = 1.0, day: int | None = -1
    ) -> None:
        """day: 이 메뉴를 먹는 날 (식단 첫날이 0). -1이면 오늘, None이면 모르는 날."""
        for dish in dishes:
            self.count_dish(dish, self.today if day == -1 else day)
            self.week_foods |= shop_keys(dish)
            for amount in dish.buy_amounts:
                self._use(amount, amount.grams * portion)

    def count_dish(self, dish: Dish, day: int | None) -> None:
        """사용 횟수만 세요 (남은 재료 양은 그대로)."""
        self.week_counts[dish.id] += 1
        self.note_foods(dish)
        if day is not None:
            self.dish_days[dish.id].append(day)

    def forget_dish(self, dish: Dish, day: int) -> None:
        """미리 세어 둔 메뉴(AI가 고른 메뉴)를 다시 고르려고 count_dish를 되돌려요."""
        self.week_counts[dish.id] -= 1
        if day in self.dish_days[dish.id]:
            self.dish_days[dish.id].remove(day)
        style = cook_style(dish)
        for f in feature_foods(dish):
            self.food_uses[f].remove(style)
            if not self.food_uses[f]:
                del self.food_uses[f]
            self.food_style_counts[(f, style)] -= 1
        self.egg_count -= protein_family(dish) == "egg"
        if (family := _protein_dish_family(dish)) is not None:
            self.family_counts[family] -= 1

    def note_foods(self, dish: Dish) -> None:
        """메뉴의 주재료와 조리법을 기억해요. 다음에 같은 재료를 쓸 때 가중치에 써요."""
        style = cook_style(dish)
        for f in feature_foods(dish):
            self.food_uses[f].append(style)
            self.food_style_counts[(f, style)] += 1
        self.egg_count += protein_family(dish) == "egg"
        if (family := _protein_dish_family(dish)) is not None:
            self.family_counts[family] += 1

    def used_count(self, dish: Dish) -> int:
        """이번 식단에 이 메뉴가 나온 횟수. 짧은 식단(SHORT_PLAN_DAYS일 이하)은 재료와 조리법이
        같은 메뉴도 같은 메뉴로 세요. 7일 식단까지 그렇게 세면 고를 메뉴가 모자라 장바구니 밖
        재료를 사게 돼서(장보기 25 → 30줄), 7일은 가중치(SAME_STYLE_REUSE_WEIGHT)로만 낮춰요."""
        if self.days > SHORT_PLAN_DAYS:
            return self.week_counts[dish.id]
        style = cook_style(dish)
        same = (self.food_style_counts[(f, style)] for f in feature_foods(dish))
        return max(self.week_counts[dish.id], *same, 0)

    def family_weight(self, dish: Dish) -> float:
        """이번 식단에 같은 단백질 재료 요리가 넉넉히 나왔으면 낮춰요."""
        family = _protein_dish_family(dish)
        if family is None or not self.spread_families:
            return 1.0
        w = math.exp(-RECENT_FAMILY_DECAY * self.recent_family_over.get(family, 0.0))
        free = max(2, int(FAMILY_USES_PER_DAY * self.days))
        return w * (FAMILY_OVERUSE_WEIGHT if self.family_counts[family] >= free else 1.0)

    def feature_cost(self, dish: Dish) -> float:
        """최적화 벌점: 이번 식단에 아직 안 나온 주재료 하나마다 NEW_FEATURE_COST (기본 밥 빼고).

        단백질 보충 메뉴는 이번 식단에 이미 쓴 횟수마다 BOOST_REPEAT_COST예요. 벌점이 없으면
        최적화가 단백질이 가장 많은 삶은 닭가슴살만 골라 식단마다 나왔어요.
        """
        over = self.family_over(dish) * FAMILY_REPEAT_COST
        if family := _protein_dish_family(dish):
            over += RECENT_FAMILY_COST * self.recent_family_over.get(family, 0.0)
        if protein_family(dish) == "egg":
            over += EGG_REPEAT_COST * self.egg_count
        if PROTEIN_BOOST_TAG in dish.tags:
            recent = BOOST_RECENT_COST if dish.id in self.recent else 0.0
            return BOOST_REPEAT_COST * self.week_counts[dish.id] + recent + over
        if PLAIN_RICE_TAG in dish.tags:
            return 0.0
        new = sum(1 for f in feature_foods(dish) if f not in self.food_uses)
        return NEW_FEATURE_COST * new + over + FOOD_REPEAT_COST * self.food_over(dish)

    def food_over(self, dish: Dish, extra: Counter[str] | None = None) -> int:
        """주재료가 질리지 않을 만큼(food_uses_free) 나온 뒤 몇 번째인지 (많이 나온 재료로 봐요).

        extra: 아직 세지 않은 메뉴(오늘 짠 메뉴)의 주재료 횟수.
        """
        free = food_uses_free(self.days)
        uses = (
            len(self.food_uses.get(f, ())) + (extra[f] if extra else 0) for f in feature_foods(dish)
        )
        return max(0, max(uses, default=0) - free + 1)

    def uses_over(self, food: str, more: int = 0) -> int:
        """주재료가 이번 식단에 질리지 않을 횟수(food_uses_free)를 넘은 만큼. more: 오늘 쓴 횟수."""
        return max(0, len(self.food_uses.get(food, ())) + more - food_uses_free(self.days))

    def family_over(self, dish: Dish) -> int:
        """같은 단백질 재료(닭·돼지·달걀 등) 요리가 이번 식단에 넉넉히 나온 뒤 몇 번째인지.

        3일에 한 번까지는 0이에요. 닭가슴살이 12일 중 10일 나와서 넣었어요 (2026-12-24).
        """
        family = _protein_dish_family(dish)
        if family is None:
            return 0
        if self.cooking_together and self.together_weight(dish) > 1:
            return 0  # 저녁과 같이 만드는 재료는 한 번 장 본 걸로 쳐요
        free = max(1, int(FAMILY_REPEAT_FREE_PER_DAY * self.days))
        return max(0, self.family_counts[family] - free + 1)

    def costs_for(self, dishes: Iterable[Dish]) -> dict[int, float]:
        return {d.id: c for d in dishes if (c := self.feature_cost(d))}

    def reuse_weight(self, dish: Dish) -> float:
        """이번 식단에 이미 나온 주재료를 다른 조리법으로 다시 쓰면 높이고(세 번째까지),
        같은 조리법이면 크게 낮춰요. 주재료가 이미 넉넉히 나왔으면 새 주재료는 낮춰요."""
        w = 1.0
        style = cook_style(dish)
        crowded = len(self.food_uses) >= NEW_FEATURE_FREE + NEW_FEATURE_PER_DAY * self.days
        for f in feature_foods(dish):
            uses = self.food_uses.get(f, ())
            if not uses and crowded:
                w *= NEW_FEATURE_WEIGHT
            if any(u == style for u in uses):
                w *= SAME_STYLE_REUSE_WEIGHT ** sum(u == style for u in uses)
            else:
                w *= REUSE_WEIGHTS[min(len(uses), len(REUSE_WEIGHTS)) - 1] if uses else 1.0
        return w * (FOOD_OVERUSE_WEIGHT if self.food_over(dish) else 1.0)

    def spaced(self, dish: Dish) -> bool:
        """같은 메뉴를 먹은 날에서 MIN_REPEAT_GAP_DAYS일 넘게 지났는지. 기본 밥은 언제나 돼요."""
        if PLAIN_RICE_TAG in dish.tags:
            return True
        return all(
            abs(self.today - d) >= MIN_REPEAT_GAP_DAYS for d in self.dish_days.get(dish.id, ())
        )

    @property
    def today(self) -> int:
        return max(self.day, 0)

    def have_urgent(self, key: str) -> float:
        """오늘·내일까지 써야 하는 남은 양 (g). 안 먹은 끼니로 남은 재료를 먼저 써요."""
        return sum(g for last, g in self.stock[key] if self.today <= last <= self.today + 1)

    def have(self, key: str) -> float:
        """오늘 쓸 수 있는 남은 양 (보관 기간 안)."""
        return sum(g for last, g in self.stock[key] if last >= self.today)

    def _use(self, amount: BuyAmount, use: float) -> None:
        """오래된 것부터 쓰고, 모자라면 이번 주 장 볼 때 판매 단위로 사요."""
        batches = sorted(
            (b for b in self.stock[amount.key] if b[0] >= self.today), key=lambda b: b[0]
        )
        for b in batches:
            take = min(b[1], use)
            b[1] -= take
            use -= take
        if use > 1e-9:
            shop_day = self.today - self.today % SHOP_EVERY_DAYS
            bought = _bought(use, amount.pack_g)
            batches.append([float(shop_day + amount.keep_days - 1), bought - use])
        self.stock[amount.key] = [b for b in batches if b[1] > 1e-9]

    # ── 메뉴 하나 ────────────────────────────────────────────────────

    def weight(self, dish: Dish, breakfast: bool = False) -> float:
        w = DISH_NAME_WEIGHT.get(dish.name, 1.0)
        if dish.id in self.recent:
            w *= RECENT_WEIGHT
        plain_rice = PLAIN_RICE_TAG in dish.tags
        if not plain_rice:
            w *= CUISINE_WEIGHT.get(dish.cuisine, 1.0)
            if self.recent_foods:
                w *= RECENT_FOOD_WEIGHT ** len(feature_foods(dish) & self.recent_foods)
        if plain_rice:
            w *= PLAIN_RICE_WEIGHT
        elif self.week_counts[dish.id]:
            w *= REPEAT_WEIGHT
        if dish.unusual:
            w *= UNUSUAL_WEIGHT
        if not plain_rice:
            w *= self.reuse_weight(dish) * self.family_weight(dish)
        if self.prefer_easy:
            w *= EFFORT_WEIGHT.get(dish.effort, HARD_WEIGHT)
        if self.goal_tag and self.goal_tag in dish.tags:
            w *= GOAL_WEIGHT
        elif self.goal_opposite_tag and self.goal_opposite_tag in dish.tags:
            w *= GOAL_OPPOSITE_WEIGHT
        if self.taste is not None and not plain_rice:
            w *= self.taste.weight(dish)
        keys = new_shop_keys(dish)
        if keys and self.week_foods:
            overlap = len(keys & self.week_foods) / len(keys)
            w *= 1 + OVERLAP_BONUS * overlap
            w *= math.exp(-NEW_FOOD_PENALTY * len(keys - self.week_foods))
        if not plain_rice:  # 기본 밥은 날마다 정해요 (start_day)
            w *= self.leftover_weight(dish)
        if breakfast:
            w *= self.breakfast_weight(dish)
        if self.cooking_together:
            w *= self.together_weight(dish)
        return w

    def together_weight(self, dish: Dish) -> float:
        """저녁과 같이 만드는 점심: 같은 주재료의 다른 요리는 높이고, 같은 요리는 낮춰요."""
        if dish.slot_role not in ("main", "one_dish") or PLAIN_RICE_TAG in dish.tags:
            return 1.0
        if dish.id in self.together_ids:
            return SAME_AS_DINNER_WEIGHT
        if (feature_foods(dish) | key_foods(dish)) & self.together_foods:
            return 1 + TOGETHER_BONUS
        return 1.0

    def leftover_weight(self, dish: Dish) -> float:
        """남은 재료를 쓰면 높이고, 새로 사서 많이 남기면 낮춰요 (1인분 기준)."""
        total = sum(a.grams for a in dish.buy_amounts)
        if total <= 0:
            return 1.0
        covered = waste = urgent = 0.0
        spoiled = 0
        since_shop = self.today % SHOP_EVERY_DAYS
        for a in dish.buy_amounts:
            have = self.have(a.key)
            covered += min(have, a.grams)
            urgent += min(self.have_urgent(a.key), a.grams)
            short = a.grams - have
            if short > 0:
                if not a.long_keep:  # 오래 두는 재료는 남아도 다음 식단에서 써요
                    waste += _bought(short, a.pack_g) - short
                if since_shop >= a.keep_days:
                    spoiled += 1
        return (
            (1 + LEFTOVER_BONUS * covered / total)
            * (1 + URGENT_BONUS * urgent / total)
            * math.exp(-WASTE_PENALTY * waste / 1000)
            * SPOILED_WEIGHT**spoiled
        )

    def breakfast_weight(self, dish: Dish) -> float:
        """아침: 전날 저녁 재료로 미리 만들어 둘 수 있는 메뉴일수록 높게. 기본 밥은 그대로."""
        if PLAIN_RICE_TAG in dish.tags:
            return 1.0
        w = 1.0
        if key_foods(dish) & self.prev_dinner_foods:
            w *= 1 + PREV_DINNER_BONUS
        if dish.name.replace(" ", "").endswith(FRESH_COOK_ENDINGS):
            w *= FRESH_COOK_WEIGHT
        return w


def _bought(short_g: float, pack_g: float | None) -> float:
    """모자란 양을 채우려고 사는 양: 판매 단위로 올림."""
    step = pack_g or LOOSE_STEP_G
    return math.ceil(short_g / step - 1e-9) * step


def _is_one_dish(pattern: Pattern) -> bool:
    return any(role == "one_dish" for role, _, _ in pattern)
