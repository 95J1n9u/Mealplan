"""한 끼 안 메뉴 조합 규칙: 같이 놓으면 어색한 두 메뉴.

끼니 틀(역할 조합)만 맞추면 "두부알찜 + 두부 구이", "볶음밥 + 떡잡채", "샐러드 + 김치찌개"처럼
어색한 조합이 나와요. 두 메뉴가 아래 중 하나에 걸리면 어색하다고 봐요.

- 같은 주재료: 많이 들어가는 재료 두 가지 중 겹치는 게 있어요
  (두부알찜 + 두부조림, 시금치무침 + 시금치국).
  밥은 빼요.
- 같은 조리 종류: 이름 끝이 같은 샐러드·구이·조림·찜·전·볶음·튀김 두 개.
- 고기·생선 요리 두 개: 주재료 두 가지 중 고기·생선이 있는 반찬은 한 끼에 하나 (국은 괜찮아요).
- 두부·달걀 반찬 두 개: 순두부 계란찜 + 두부 구이, 계란찜 + 계란말이처럼 같은 단백질 재료.
  한 그릇 요리(덮밥 등)에도 고기·생선 반찬은 안 놓아요.
  단백질 보충 메뉴(protein_boost)는 목표를 맞추려고 더하는 거라 빼요.
- 탄수화물 겹침: 떡·면·감자·고구마처럼 탄수화물이 많은 반찬은 한 끼에 하나이고,
  한 그릇 요리와는 같이 안 놓아요 (떡볶이 + 감자채볶음). 영양 숫자나 주재료로 판정해요.
  밥 옆의 양식·중식·일식 감자 요리(매시드 포테이토)도 겹친다고 봐요. 한식 밥반찬(감자조림)은 돼요.
- 양식과 섞기: 양식 메뉴와 한식 국·찌개, 양식 메뉴와 다른 분류의 한 그릇 요리.
- 나라 섞기: 한 끼에 한식·중식·일식·양식이 섞여요 (`mixed_cuisine`). 끼니마다 다른 건 괜찮아요.
  기본 밥·간식·'기타' 분류는 어디에나 놓여요.

하루 안의 다른 끼니끼리도 봐요. 같은 재료는 괜찮지만 요리(조리법, `cook_style`)는 달라야 해요.
점심 연어회 + 저녁 연어 구이, 점심 양배추쌈 + 저녁 양배추볶음은 괜찮고, 점심 닭가슴살 구이 +
저녁 닭다리 구이(`day_clash`: 주반찬·한 그릇 요리의 단백질 재료와 조리법이 같아요), 점심
양배추볶음 + 저녁 돼지고기 양배추볶음(`day_same_food`: 눈에 띄는 주재료 `feature_foods`와
조리법이 같아요)은 단조로워요.

최적화는 어색한 조합에 벌점을 줘서 되도록 피하고(못 피하면 영양 목표가 먼저예요),
AI가 고른 끼니도 같은 규칙으로 검사해요.
"""

from itertools import combinations

from app.planner.templates import PLAIN_RICE_TAG, PROTEIN_BOOST_TAG
from app.planner.types import Dish, is_stew, per_dish

# 이름이 이걸로 끝나면 그 조리 종류예요. 나물·무침은 두 개여도 흔해서 넣지 않아요.
COOK_TYPES = ("샐러드", "구이", "조림", "찜", "전", "볶음", "튀김")
# 주재료 이름(식약처 이름 첫 단계)이 이걸로 시작하면 고기·생선
MEAT_FISH_FOODS = (
    "닭", "돼지", "소고기", "쇠고기", "오리", "양고기", "베이컨", "햄", "소시지",
    "연어", "고등어", "갈치", "대구", "명태", "동태", "황태", "조기", "삼치", "장어", "참치",
    "꽁치", "가자미", "북어", "병어", "민어", "아귀", "멸치", "넙치", "광어", "임연수", "다랑어",
    "오징어", "새우", "게", "꽃게", "낙지", "주꾸미", "문어", "홍합", "바지락", "굴", "전복",
    "관자",
)  # fmt: skip
# 이름만 다른 같은 재료: 북엇국 옆에 황태채볶음이 나왔어요
SAME_FOOD_PREFIXES = (("북어", "황태"),)
# 단백질 재료 종류: 주재료 이름(식약처 이름 첫 단계)이 이걸로 시작하면 그 종류
PROTEIN_FAMILIES: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("chicken", ("닭", "오리")),
    ("pork", ("돼지", "베이컨", "햄", "소시지")),
    ("beef", ("소고기", "쇠고기", "양고기")),
    ("fish", ("연어", "고등어", "갈치", "대구", "명태", "동태", "황태", "조기", "삼치", "장어",
              "참치", "꽁치", "가자미", "병어", "민어", "아귀", "북어", "생선", "넙치", "광어",
              "임연수", "다랑어")),
    ("seafood", ("오징어", "새우", "게", "꽃게", "낙지", "주꾸미", "문어", "홍합", "바지락", "굴",
                 "전복", "관자", "어묵")),
    ("tofu", ("두부", "유부", "순두부")),
    ("egg", ("달걀", "계란", "메추리")),
)  # fmt: skip
# 하루 안 끼니끼리 단백질 재료를 비교하는 역할 (주반찬, 한 그릇 요리. 든든한 찌개도 같이 봐요)
DAY_PROTEIN_ROLES = ("main", "one_dish")
# 같은 주재료로 치지 않는 것 (밥)
NOT_MAIN_FOODS = ("쌀밥", "현미밥", "멥쌀", "찹쌀", "보리밥")
# 탄수화물 열량 비율과 양이 이 이상이면 탄수화물 반찬
STARCH_RATIO = 0.55
STARCH_MIN_CARB_G = 20.0
STARCH_ROLES = ("side", "main", "soup")
# 첫째 주재료가 이걸로 시작하면 탄수화물 반찬 (감자조림, 고구마맛탕, 옥수수전 등)
STARCH_FIRST_FOODS = ("감자", "고구마", "옥수수")
# 주재료 두 가지 중 하나가 이걸로 시작하면 탄수화물 반찬 (떡꼬치, 잡채, 볶음면 등)
STARCH_ANY_FOODS = (
    "떡", "가래떡", "당면", "국수", "소면", "우동", "라면", "쫄면", "스파게티", "파스타",
    "마카로니", "냉면", "메밀",
)  # fmt: skip
# 잎·줄기는 재료 이름이 "고구마"여도 채소예요 (고구마잎무침)
STARCH_NOT_NAMES = ("고구마잎", "고구마줄기", "고구마순")
KOREAN_SOUP_ROLES = ("soup",)
# 고기·생선 이름으로 시작해도 고기·생선 반찬으로 치지 않는 것 (게맛살은 어묵처럼 가공품)
NOT_MEAT_FISH_FOODS = ("게맛살",)
# 마른 밑반찬은 고기 주반찬 옆에 흔히 놓여서 고기·생선 반찬으로 치지 않아요 (멸치볶음, 진미채 등)
DRY_SIDE_NAMES = ("멸치", "진미채", "오징어채", "건새우", "황태채", "북어채", "쥐포")
# 눈에 띄는 주재료로 치지 않는 향신 채소·깨 (여러 메뉴에 조금씩 들어가 겹쳐도 티가 안 나요)
AROMATIC_FOODS = (
    "마늘", "양파", "파", "대파", "쪽파", "실파", "생강", "고추", "풋고추", "청양고추", "홍고추",
    "참깨", "깨", "들깨",
)  # fmt: skip
# 한 끼 반찬(주반찬·반찬)에 두 번 나오면 겹치는 단백질 재료 종류
ONE_PER_MEAL_FAMILIES = ("tofu", "egg")


@per_dish
def cook_type(dish: Dish) -> str | None:
    compact = dish.name.replace(" ", "")
    return next((t for t in COOK_TYPES if compact.endswith(t)), None)


@per_dish
def key_foods(dish: Dish) -> frozenset[str]:
    """많이 들어가는 재료 두 가지 (밥 빼고). 기본 밥(콩밥·잡곡밥 등)은 주재료가 없다고 봐요.

    밥을 먼저 빼고 두 가지를 세요. 밥까지 세면 소고기 청경채덮밥(밥, 소고기, 청경채)에서 청경채를
    놓쳐 청경채볶음이 같이 나왔어요. 향신 채소는 첫째 재료일 때만 세요: 마늘이 둘째인 메뉴끼리
    겹친다고 봐서 스테이크 옆에 채소볶음을 못 놓았어요 (2026-12-25).
    """
    if PLAIN_RICE_TAG in dish.tags:
        return frozenset()
    foods = [f for f in dish.main_foods if f not in NOT_MAIN_FOODS]
    return frozenset([f for i, f in enumerate(foods) if i == 0 or f not in AROMATIC_FOODS][:2])


@per_dish
def feature_foods(dish: Dish) -> frozenset[str]:
    """먹을 때 눈에 띄는 주재료: 주재료 두 가지에서 향신 채소를 빼요.

    기본 밥과 단백질 보충 메뉴(목표를 맞추려고 더하는 삶은 닭가슴살 등)는 없다고 봐요.
    """
    if PROTEIN_BOOST_TAG in dish.tags:
        return frozenset()
    return frozenset(f for f in key_foods(dish) if f not in AROMATIC_FOODS)


@per_dish
def _food_groups(dish: Dish) -> frozenset[int]:
    """주재료가 드는 "같은 재료로 치는 이름" 묶음(SAME_FOOD_PREFIXES)의 번호."""
    return frozenset(
        i
        for i, names in enumerate(SAME_FOOD_PREFIXES)
        if any(f.startswith(names) for f in key_foods(dish))
    )


# 같은 주재료를 하루 이만큼까지 (food_uses_free)
FOOD_USES_PER_DAY = 0.6

# 조리법: 이름 끝으로 나눠요 (앞에 있는 것부터 봐요. 볶음밥은 볶음보다 먼저)
COOK_STYLES: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("밥", ("볶음밥", "덮밥", "비빔밥", "주먹밥", "김밥", "국밥", "솥밥", "리조또")),
    ("면", ("국수", "우동", "라면", "냉면", "파스타", "스파게티", "쫄면", "칼국수", "막국수")),
    ("찌개", ("찌개", "전골")),
    ("국", ("국", "탕")),
    ("볶음", ("볶음", "잡채")),
    ("구이", ("구이", "스테이크")),
    ("조림", ("조림", "장조림")),
    ("찜", ("찜",)),
    ("전", ("전", "부침", "부침개", "말이")),
    ("튀김", ("튀김", "가스", "강정")),
    ("무침", ("무침", "나물", "겉절이")),
    ("생채소", ("샐러드", "쌈", "생채")),
    ("김치", ("김치", "깍두기", "장아찌", "피클")),
)  # fmt: skip


@per_dish
def cook_style(dish: Dish) -> str:
    """조리법 (볶음·구이·국·무침·생채소 등). 이름으로 모르면 역할로 둬요 (국 역할은 국)."""
    compact = dish.name.replace(" ", "")
    for style, endings in COOK_STYLES:
        if compact.endswith(endings):
            return style
    return "국" if dish.slot_role == "soup" else dish.slot_role


@per_dish
def is_meat_fish(dish: Dish) -> bool:
    """주재료 두 가지 중 고기·생선이 있는 반찬 (밥·국·간식은 빼요). 단백질 보충 메뉴는 세요.

    첫째 재료만 보면 아몬드치킨볼(우유, 닭고기)이나 통삼겹맥적구이(사골육수, 돼지고기)를 놓쳐요.
    """
    # 단백질 보충 메뉴(삶은 닭가슴살, 참치캔 등)도 고기·생선이면 세요. 안 세면 연어구이 옆에
    # 닭가슴살이 또 붙었어요 (2026-12-24, 12일 식단 점검)
    boost = PROTEIN_BOOST_TAG in dish.tags
    if dish.slot_role not in ("main", "side") and not boost:
        return False
    if dish.slot_role == "side" and any(n in dish.name for n in DRY_SIDE_NAMES):
        return False
    return any(
        f.startswith(MEAT_FISH_FOODS) and not f.startswith(NOT_MEAT_FISH_FOODS)
        for f in dish.main_foods[:2]
    )


@per_dish
def is_starchy(dish: Dish) -> bool:
    """탄수화물이 많은 반찬·국 (떡, 면, 잡채, 감자·고구마 요리 등).

    영양 숫자로 보거나(탄수화물 양과 비율), 주재료로 봐요. 감자고추채볶음처럼 기름이 많아
    탄수화물 비율이 낮아도 주재료가 감자면 탄수화물 반찬이에요.
    """
    if dish.slot_role not in STARCH_ROLES:
        return False
    n = dish.per_serving
    if n.kcal > 0 and n.carb >= STARCH_MIN_CARB_G and n.carb * 4 / n.kcal >= STARCH_RATIO:
        return True
    foods = dish.main_foods
    if (
        foods
        and foods[0].startswith(STARCH_FIRST_FOODS)
        and not any(w in dish.name.replace(" ", "") for w in STARCH_NOT_NAMES)
    ):
        return True
    return any(f.startswith(STARCH_ANY_FOODS) for f in foods[:2])


@per_dish
def meal_cuisine(dish: Dish) -> str | None:
    """한 끼를 같은 나라 요리로 맞출 때의 분류. 어디에나 어울리는 메뉴면 None.

    기본 밥, 간식(삶은 달걀·프로틴 음료 등), 분류가 '기타'인 메뉴는 어디에나 놓여요.
    단백질 보충 메뉴라도 반찬·주반찬(두부 구이, 닭가슴살 구이)은 자기 분류를 따라요
    (알리오올리오 + 두부 구이는 어색해요).
    """
    if PLAIN_RICE_TAG in dish.tags or dish.slot_role == "snack" or dish.cuisine in ("other", ""):
        return None
    return dish.cuisine


def mixed_cuisine(a: Dish, b: Dish) -> bool:
    """한 끼에 한식·중식·일식·양식이 섞여요 (끼니마다 달라도 한 끼 안에서는 하나)."""
    ca, cb = meal_cuisine(a), meal_cuisine(b)
    return ca is not None and cb is not None and ca != cb


def clash(a: Dish, b: Dish) -> str | None:
    """두 메뉴를 한 끼에 같이 놓으면 어색한 이유. 괜찮으면 None."""
    if a.id == b.id:
        return None
    if key_foods(a) & key_foods(b) or _food_groups(a) & _food_groups(b):
        return "same_food"
    # 고기·생선 두 개를 조리법 겹침보다 먼저 봐요: 최적화가 two_meat_fish만 강한 조건으로
    # 막아서, 볶음 + 볶음이면 same_cook_type으로 나와 벌점만 받고 통과했어요 (2026-12-24)
    if is_meat_fish(a) and is_meat_fish(b):
        return "two_meat_fish"
    type_a = cook_type(a)
    if type_a and type_a == cook_type(b):
        return "same_cook_type"
    if same_side_protein(a, b):
        return "same_protein"
    for x, y in ((a, b), (b, a)):
        if x.slot_role == "one_dish" and is_meat_fish(y):
            return "two_meat_fish"
        if is_starchy(x) and (is_starchy(y) or y.slot_role == "one_dish"):
            return "two_starches"
        if x.cuisine == "western":
            if y.slot_role in KOREAN_SOUP_ROLES and y.cuisine == "korean":
                return "western_with_soup"
            if "one_dish" in (x.slot_role, y.slot_role) and y.cuisine != "western":
                return "western_mix"
    if mixed_cuisine(a, b):
        return "mixed_cuisine"
    for x, y in ((a, b), (b, a)):
        # 밥 + 양식 수프(미네스트로네)는 어색해요. 밥 + 스테이크는 괜찮아요
        if PLAIN_RICE_TAG in x.tags and y.cuisine == "western" and y.slot_role == "soup":
            return "rice_with_western_soup"
        # 밥 + 매시드 포테이토는 탄수화물이 겹쳐요. 감자조림·잡채 같은 한식 밥반찬은 돼요
        if PLAIN_RICE_TAG in x.tags and y.cuisine != "korean" and is_starchy(y):
            return "rice_with_starch"
    return None


@per_dish
def protein_family(dish: Dish) -> str | None:
    """주재료 두 가지(밥 빼고) 중 처음 나오는 단백질 재료 종류."""
    for food in [f for f in dish.main_foods if f not in NOT_MAIN_FOODS][:2]:
        for family, prefixes in PROTEIN_FAMILIES:
            if food.startswith(prefixes):
                return family
    return None


def same_side_protein(a: Dish, b: Dish) -> bool:
    """두부 반찬 두 개, 달걀 반찬 두 개처럼 한 끼 반찬의 단백질 재료가 겹쳐요."""
    for d in (a, b):
        if d.slot_role not in ("main", "side") or PROTEIN_BOOST_TAG in d.tags:
            return False
    family = protein_family(a)
    return family in ONE_PER_MEAL_FAMILIES and family == protein_family(b)


@per_dish
def is_day_main(dish: Dish) -> bool:
    """끼니의 중심이 되는 메뉴: 주반찬, 한 그릇 요리, 든든한 찌개 (단백질 보충 메뉴는 빼요)."""
    if PROTEIN_BOOST_TAG in dish.tags:
        return False
    return dish.slot_role in DAY_PROTEIN_ROLES or is_stew(dish)


def day_clash(a: Dish, b: Dish) -> bool:
    """하루 안 다른 두 끼니에 놓으면 단조로운 두 메뉴.

    주반찬·한 그릇 요리끼리 단백질 재료(닭·돼지·소·생선 등)와 조리법이 같으면 단조로워요.
    같은 재료라도 요리가 다르면(연어회 + 연어 구이) 괜찮아요.
    """
    for d in (a, b):
        if not is_day_main(d):
            return False
    if a.id == b.id:
        return False
    family = protein_family(a)
    return family is not None and family == protein_family(b) and cook_style(a) == cook_style(b)


def day_same_family(a: Dish, b: Dish) -> bool:
    """하루 안 다른 두 끼니의 주반찬·한 그릇 요리가 같은 단백질 재료(닭·닭, 돼지·돼지)예요.

    조리법이 달라도(닭가슴살 스테이크 + 닭가슴살 고추장볶음) 하루에 두 번이면 단조로워요.
    단백질 보충 메뉴는 따로 세지 않아요: 세면 단백질 목표가 아주 높은 날(하루 P225g 등)
    닭가슴살을 못 써서 단백질이 모자랐어요 (2026-12-22). 보충 메뉴는 후보를 뽑을 때 단백질
    재료를 고르게 나눠서(RulePicker._weighted_sample) 덜 겹치게 해요.
    """
    for d in (a, b):
        if not is_day_main(d):
            return False
    if a.id == b.id:
        return False
    family = protein_family(a)
    return family is not None and family == protein_family(b)


def day_same_side_protein(a: Dish, b: Dish) -> bool:
    """하루 안 다른 두 끼니에 두부 메뉴(또는 달걀 메뉴)가 또 있어요 (두부조림 + 두부 구이).

    반찬과 단백질 보충 메뉴까지 봐요. 막지는 않고 되도록 피해요: 단백질 목표가 높으면 필요해요.
    """
    if a.id == b.id:
        return False
    family = protein_family(a)
    return family in ONE_PER_MEAL_FAMILIES and family == protein_family(b)


def day_same_food(a: Dish, b: Dish) -> bool:
    """하루 안 다른 두 끼니에 놓으면 주재료와 조리법이 같은 두 메뉴.

    양배추볶음 + 돼지고기 양배추볶음은 단조롭고, 양배추쌈 + 양배추볶음은 괜찮아요.
    """
    return (
        a.id != b.id
        and bool(feature_foods(a) & feature_foods(b))
        and cook_style(a) == cook_style(b)
    )


def day_shares_food(a: Dish, b: Dish) -> bool:
    """하루 안 다른 두 끼니에 같은 주재료가 또 나와요 (점심 가지 간장조림 + 저녁 가지나물).

    조리법이 다르면 괜찮지만, 다른 날로 나눌 수 있으면 나눠요 (2026-12-25).
    """
    return a.id != b.id and bool(feature_foods(a) & feature_foods(b))


def day_repeat(a: Dish, b: Dish) -> bool:
    """하루 안 다른 두 끼니에 놓으면 단조로운 두 메뉴 (위의 day_ 규칙 모두)."""
    return (
        day_clash(a, b)
        or day_same_food(a, b)
        or day_same_family(a, b)
        or day_same_side_protein(a, b)
    )


def food_uses_free(days: int) -> int:
    """한 식단에서 같은 주재료가 나와도 질리지 않는 횟수 (3일이면 2번, 7일이면 4번).

    적은 재료로 짜다 보니 3일 여섯 끼 중 다섯 끼에 가지가 나왔어요 (2026-12-25).
    """
    return max(2, round(days * FOOD_USES_PER_DAY))


def meal_clashes(dishes: list[Dish]) -> list[tuple[Dish, Dish, str]]:
    """한 끼 메뉴 중 어색한 두 메뉴와 이유."""
    out = []
    for a, b in combinations(dishes, 2):
        reason = clash(a, b)
        if reason:
            out.append((a, b, reason))
    return out
