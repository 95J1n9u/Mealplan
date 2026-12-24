"""사진으로 먹은 메뉴 찾기 (구독).

사진은 Claude에게 보내 음식 이름만 받고 바로 버려요. 서버에 저장하거나 로그에 남기지 않아요.
칼로리·양 같은 숫자는 Claude가 만들지 않아요. 받은 이름으로 우리 메뉴·식약처 표를 찾아
영양은 언제나 DB 값으로 보여줘요. 사용자가 후보에서 고르고 고쳐서 기록해요.
"""

import re

from pydantic import BaseModel, Field

from app.planner.llm import LLMClient, LLMResult

MAX_NAMES = 6
MAX_IMAGE_BYTES = 1_500_000
# 이름에 붙은 수량 (2개, 1인분, 300g …)은 지워요
_AMOUNT = re.compile(
    r"\d+(\.\d+)?\s*(개|인분|그릇|조각|팩|봉지?|캔|병|컵|장|마리|줄|kcal|ml|g)?", re.I
)
MEDIA_TYPES = ("image/jpeg", "image/png", "image/webp")

SYSTEM = """너는 한국 음식 사진을 보고 음식 이름만 알려주는 도우미야.
- 사진에 보이는 음식을 한국에서 흔히 부르는 메뉴 이름으로, 많이 보이는 것부터 최대 6개 적어.
- 맞춤법은 표준어로 적어 (돈가스, 자장면). 일본식 라멘은 라멘으로 적어.
- 반찬도 하나씩 구체적으로 적어 (그냥 "김치" 대신 배추김치, 깍두기, 단무지처럼).
- 소스, 양념, 와사비, 소금처럼 따로 먹지 않는 것은 빼.
- 편의점·배달 음식이면 흔한 상품 종류 이름으로 적어 (예: 삼각김밥, 닭가슴살 도시락, 떡볶이).
- 칼로리, 무게, 양, 숫자는 절대 쓰지 마.
- 음식이 아니거나 알아볼 수 없으면 빈 목록을 돌려줘."""


class PhotoGuess(BaseModel):
    names: list[str] = Field(default_factory=list, max_length=MAX_NAMES)


async def guess_names(llm: LLMClient, image_b64: str, media_type: str) -> LLMResult[PhotoGuess]:
    content = [
        {
            "type": "image",
            "source": {"type": "base64", "media_type": media_type, "data": image_b64},
        },
        {"type": "text", "text": "이 사진 속 음식 이름을 알려줘."},
    ]
    return await llm.complete(SYSTEM, content, PhotoGuess)


def clean_names(guess: PhotoGuess | None) -> list[str]:
    """이름만 남겨요: 숫자·괄호 설명은 빼고, 겹치는 이름은 하나로."""
    out: list[str] = []
    for raw in (guess.names if guess else [])[:MAX_NAMES]:
        name = " ".join(_AMOUNT.sub(" ", raw.split("(")[0]).split())
        if 1 <= len(name) <= 30 and name not in out:
            out.append(name)
    return out
