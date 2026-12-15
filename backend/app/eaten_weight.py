"""먹는 양(g) 추정과 국물 요리 판정.

레시피 1인분 무게는 넣는 재료를 모두 더한 값이라, 끓이며 날아가는 물까지 들어가요
(예: 닭죽 909g 중 물 700g). 식단에서 한 끼 양을 보여주고 제한할 때는 실제로 먹는 양을 써요.

- 국물 요리(국·탕·찌개·죽·국수 등): 물은 국물로 남지만 한 그릇까지만 쳐요
  (국 역할 400g, 한 그릇 요리 650g). 건더기가 그보다 무거우면 건더기 무게를 써요.
- 그 밖의 요리(조림·볶음·찜 등): 물은 졸아서 날아간다고 보고 빼요.
- 물이 없는 메뉴는 레시피의 1인분 무게를 그대로 써요.

영양 계산과 장보기는 그대로예요 (물은 영양이 0이고 장보기에서도 빠져요).
"""

from collections.abc import Iterable

SOUP_ROLE = "soup"
SOUP_BOWL_G = 400.0
ONE_BOWL_G = 650.0

# 이름이 이것으로 끝나면 국물 요리예요 (탕수육처럼 중간에 든 건 아니에요).
LIQUID_ENDINGS = (
    "국",
    "탕",
    "찌개",
    "전골",
    "죽",
    "스프",
    "수프",
    "국시",
    "국수",
    "국밥",
    "냉면",
    "막국수",
    "칼국수",
    "수제비",
    "우동",
    "라면",
    "짬뽕",
    "샤브샤브",
    "나베",
)
# 국물 요리가 아닌데 위 끝말로 끝나는 이름
LIQUID_EXCEPTIONS = ("그라탕", "비빔국수", "볶음국수", "볶음우동", "볶음라면", "쫄면")
WATER_NAMES = ("물",)


def is_liquid_dish(name: str, slot_role: str) -> bool:
    """국물을 떠먹는 요리인지. 한 끼에 국물 요리는 하나만 넣어요."""
    if slot_role == SOUP_ROLE:
        return True
    compact = name.replace(" ", "")
    if compact.endswith(LIQUID_EXCEPTIONS):
        return False
    return compact.endswith(LIQUID_ENDINGS)


def _is_water(food_name: str) -> bool:
    return food_name.split("_")[0].strip() in WATER_NAMES


def eaten_grams(
    name: str,
    slot_role: str,
    recipe_g: float | None,
    ingredients: Iterable[tuple[str, float]],
) -> float | None:
    """1인분을 먹을 때의 무게(g). ingredients는 (재료 이름, 1인분 g)."""
    total = water = 0.0
    for food_name, grams in ingredients:
        g = grams or 0.0
        total += g
        if _is_water(food_name):
            water += g
    if water <= 0:
        return recipe_g if recipe_g else (total or None)
    solids = total - water
    if is_liquid_dish(name, slot_role):
        bowl = SOUP_BOWL_G if slot_role == SOUP_ROLE else ONE_BOWL_G
        return round(max(solids, min(total, bowl)), 1)
    return round(solids, 1) if solids > 0 else round(total, 1)
