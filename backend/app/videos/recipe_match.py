"""영상 설명란의 재료 목록과 우리 레시피 재료가 얼마나 맞는지.

요리 영상은 설명란에 재료와 양을 적는 일이 많아요. 제목만 보고 고르면 '미역국' 메뉴에
소고기 미역국 영상이 붙는 식으로 재료가 어긋나서, 설명란 재료로 한 번 더 맞춰 봐요.
설명란 글은 고를 때만 쓰고 앱에 보여주거나 저장하지 않아요.
"""

import re

from app.videos.picker import GENERIC_FOODS, PROTEIN_GROUPS, food_word

# 재료 줄: 숫자와 단위가 있거나 "약간·조금·적당량"
AMOUNT = re.compile(
    r"\d+(?:[./]\d+)?\s*(?:g|kg|ml|mL|L|T|t|큰술|작은술|스푼|숟가락|컵|개|알|장|쪽|줌|대|모|마리|봉|팩|공기|인분|포기|cm)"
    r"|약간|조금|적당량|(?:한|반)\s?(?:꼬집|줌|스푼|개|모|대|컵|봉|포기|마리)"
)
SKIP = re.compile(r"http|구독|좋아요|알림|협찬|광고|문의|instagram|인스타|#", re.I)
TOP = 5  # 많이 든 재료 몇 개까지 맞춰 볼지


def ingredient_lines(desc: str) -> list[str]:
    out = []
    for line in desc.splitlines():
        line = line.strip(" -•·*\t")
        if 2 <= len(line) <= 80 and AMOUNT.search(line) and not SKIP.search(line):
            out.append(line)
    return out


def _groups(text: str) -> set[int]:
    return {i for i, g in enumerate(PROTEIN_GROUPS) if any(w in text for w in g)}


def _found(word: str, text: str) -> bool:
    if word in text:
        return True
    # 긴 이름은 뒷말로도 찾아요 (배추김치 ↔ 김치). '고기'만 같은 건 빼요
    if len(word) >= 4 and any(
        word[i:] in text for i in range(1, len(word) - 1) if word[i:] != "고기"
    ):
        return True
    # 같은 고기·해물 묶음이면 맞다고 봐요 (돼지고기 ↔ 삼겹살)
    return bool(_groups(word) & _groups(text))


def recipe_match(description: str, foods: tuple[str, ...]) -> float | None:
    """맞는 정도. 설명란에 재료 목록이 없으면 None.

    많이 든 재료(양념 빼고) 중 설명란에 있는 비율에서, 우리 레시피에 없는 고기·해물
    묶음이 설명란에 있을 때마다 0.5씩 빼요.
    """
    text = "".join(ingredient_lines(description)).replace(" ", "")
    if not text:
        return None
    words: list[str] = []
    for f in foods:
        w = food_word(f)
        if len(w) >= 2 and w not in GENERIC_FOODS and w not in words:
            words.append(w)
    if not words:
        return None
    words = words[:TOP]
    ratio = sum(_found(w, text) for w in words) / len(words)
    extra = len(_groups(text) - _groups("".join(food_word(f) for f in foods)))
    return ratio - 0.5 * extra
