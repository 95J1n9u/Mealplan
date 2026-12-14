"""화면에 보여줄 이름. DB의 식품 이름(식약처 표기)은 그대로 두고, 응답에서만 읽기 쉽게 바꿔요.

예: "가지_생것" → "가지", "고추_빨간색_말린것" → "고추 (빨간색, 말린것)",
    "오징어류_오징어_육_생것_대표_평균" → "오징어"
"""

import re

# 장보기에 도움이 안 되는 표기 (상태 기본값, 통계 표기, 부위 일반어)
_DROP = {"생것", "대표", "평균", "육", "재배", "국산", "수입", "자연산", "양식"}
_REGIONS = {
    "서울", "경기", "인천", "강원", "충북", "충남", "대전", "세종", "전북", "전남", "광주",
    "경북", "경남", "대구", "울산", "부산", "제주",
}  # fmt: skip
_MONTH = re.compile(r"^\d{1,2}월$")


def food_label(name: str) -> str:
    parts = [p.strip() for p in name.split("_") if p.strip()]
    if not parts:
        return name
    # "오징어류_오징어"처럼 분류 다음에 이름이 오면 이름을 앞에 둬요.
    if len(parts) > 1 and parts[0].endswith("류"):
        parts = parts[1:]
    head, rest = parts[0], parts[1:]
    rest = [p for p in rest if p not in _DROP and p not in _REGIONS and not _MONTH.match(p)]
    return f"{head} ({', '.join(rest)})" if rest else head
