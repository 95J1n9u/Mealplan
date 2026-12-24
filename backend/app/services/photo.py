"""사진으로 먹은 메뉴 찾기 (구독).

사진은 Claude에게 보내 음식 이름만 받고 바로 버려요. 서버에 저장하거나 로그에 남기지 않아요.
칼로리·양 같은 숫자는 Claude가 만들지 않아요. 받은 이름으로 우리 메뉴·식약처 표를 찾아
영양은 언제나 DB 값으로 보여줘요. 사용자가 후보에서 고르고 고쳐서 기록해요.
"""

import re
from dataclasses import dataclass
from typing import Literal

from pydantic import BaseModel, Field

from app.planner.llm import LLMClient, LLMResult

MAX_NAMES = 12
MAX_IMAGE_BYTES = 1_500_000
# 이름에 붙은 수량 (2개, 1인분, 300g …)은 지워요
_AMOUNT = re.compile(
    r"\d+(\.\d+)?\s*(개|인분|그릇|조각|팩|봉지?|캔|병|컵|장|마리|줄|kcal|ml|g)?", re.I
)
MEDIA_TYPES = ("image/jpeg", "image/png", "image/webp")

SYSTEM = """너는 한국 음식 사진을 보고 음식을 알아보는 도우미야.
- 사진에 보이는 음식을 하나도 빠짐없이 적어.
  백반·한정식처럼 반찬이 많으면 접시마다 하나씩, 최대 12개.
  밥, 국·찌개, 김, 나물, 김치, 장아찌, 쌈채소도 하나씩 적어.
- 초장·쌈장·간장 종지, 와사비, 소금처럼 따로 먹지 않는 것은 빼.
- 생김새를 보고 신중하게 골라. 헷갈리기 쉬운 것:
  족발(껍질 붙은 돼지 다리 편육, 뼈 단면) ↔ 닭구이·간장 닭구이,
  보쌈(삶은 돼지고기를 썰어 쌈과 같이) ↔ 수육,
  무생채(가늘게 채 썬 무) ↔ 깍두기(깍둑 썬 무) ↔ 무말랭이(쪼글쪼글 마른 무),
  막국수(회색·갈색 메밀면, 김가루·깨) ↔ 냉면(가늘고 질긴 면, 동그란 그릇, 오이·배·삶은 달걀 반쪽),
  두부조림(간장·고춧가루 양념에 조린 두부) ↔ 두부김치(볶은 김치와 데친 두부),
  콩나물무침 ↔ 숙주나물, 진미채볶음(붉은 양념 오징어채) ↔ 무생채, 시금치나물 ↔ 열무·얼갈이 나물.
  생선구이는 생김새로 종류를 골라 (고등어구이, 조기구이, 갈치구이, 삼치구이, 가자미구이).
- name: 보이는 그대로 구체적인 이름 (예: 매운 돈코츠 라멘, 등심 돈카츠, 깍두기). 맞춤법은 표준어.
  애매해도 가장 그럴듯한 이름 하나만 ("A 또는 B"처럼 쓰지 마).
  box는 그 접시 하나만 꼭 맞게 감싸. 옆 접시와 겹치지 않게.
- search: 음식 DB에서 찾을 흔한 음식 이름 하나 (예: 라면, 돈가스, 깍두기, 고등어구이, 시금치나물).
  상품 상표 이름은 쓰지 마. 편의점·배달 음식이면 흔한 상품 종류 이름 (예: 삼각김밥, 떡볶이).
- amount: 한국 식당 1인분과 비교한 양. 적으면 small, 보통이면 normal, 많으면 large.
  반찬 접시 하나는 반찬 1인분으로 봐.
- box: 사진에서 그 음식이 있는 곳 [왼쪽, 위, 오른쪽, 아래], 사진 너비·높이를 1로 친 0~1 사이 비율.
- 칼로리, 그램, 영양 숫자는 절대 쓰지 마.
- 음식이 아니거나 알아볼 수 없으면 빈 목록을 돌려줘."""

# 양 단계 → 인분 (AI는 단계만 고르고, 영양은 언제나 DB 1인분 × 이 값이에요. 2026-12-24 허용)
AMOUNT_PORTION = {"small": 0.7, "normal": 1.0, "large": 1.5}


class PhotoFood(BaseModel):
    name: str
    search: str = ""
    amount: Literal["small", "normal", "large"] = "normal"
    box: list[float] = Field(default_factory=list)


class PhotoGuess(BaseModel):
    foods: list[PhotoFood] = Field(default_factory=list)


async def guess_names(llm: LLMClient, image_b64: str, media_type: str) -> LLMResult[PhotoGuess]:
    content = [
        {
            "type": "image",
            "source": {"type": "base64", "media_type": media_type, "data": image_b64},
        },
        {"type": "text", "text": "이 사진 속 음식을 알려줘."},
    ]
    return await llm.complete(SYSTEM, content, PhotoGuess)


def _clean(raw: str) -> str:
    # "장조림 또는 장아찌" → 앞의 이름 하나만
    raw = re.split(r"\s*(?:또는|/|혹은)\s*", raw.split("(")[0])[0]
    return " ".join(_AMOUNT.sub(" ", raw).split())


def _box(raw: list[float]) -> list[float] | None:
    """0~1 비율 네 개이고 왼쪽<오른쪽, 위<아래일 때만 써요."""
    if len(raw) != 4:
        return None
    x0, y0, x1, y1 = (min(max(float(v), 0.0), 1.0) for v in raw)
    if x1 - x0 < 0.02 or y1 - y0 < 0.02:
        return None
    return [round(x0, 3), round(y0, 3), round(x1, 3), round(y1, 3)]


@dataclass(frozen=True)
class FoodGuess:
    name: str
    search: str
    portion: float
    box: list[float] | None


def clean_foods(guess: PhotoGuess | None) -> list[FoodGuess]:
    """이름만 남기고(숫자·괄호 설명은 빼요) 겹치는 음식은 하나로. 양 단계는 인분으로 바꿔요."""
    out: list[FoodGuess] = []
    for f in (guess.foods if guess else [])[:MAX_NAMES]:
        name = _clean(f.name)
        search = _clean(f.search) or name
        if not 1 <= len(name) <= 30 or len(search) > 30 or any(o.name == name for o in out):
            continue
        out.append(FoodGuess(name, search, AMOUNT_PORTION.get(f.amount, 1.0), _box(f.box)))
    return out
