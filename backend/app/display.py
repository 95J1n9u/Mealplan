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


# ── 장보기 이름 ──────────────────────────────────────────────────────
# 장을 볼 때는 품종·산지·조리 상태가 달라도 같은 걸 사요 ("감자_로즈밸리_삶은것" → "감자").
# 사는 물건이 달라지는 표기만 남겨요: 말린 것·가루·절임, 잎·줄기·뿌리, 쌀 종류, 고기 부위,
# 이름은 같아도 다른 채소(늙은호박, 꽈리고추 등).
_BUY_KEEP = {
    "말린것", "분말화한것", "가루", "소금에 절인것", "식초에 절인것", "젓갈", "젓갈(액젓)",
    "줄기", "잎", "뿌리", "뿌리줄기", "순", "싹",
    "백미", "현미", "흑미",
    "늙은호박", "국수호박", "차요테",
    "다리", "가슴", "날개", "목", "안심", "등심", "목심", "앞다리", "뒷다리", "삼겹살",
    "갈비", "양지", "사태", "설도", "우둔", "어깨", "간", "닭발", "내장", "알",
}  # fmt: skip
_BUY_ALIASES = {
    "발아현미": "현미", "칠분도미": "백미", "분말화한것": "가루",
    "말린것에 당류를 가한것": "말린것",
}  # fmt: skip
# "파"(품종 없이)는 대파로 사요
# 쌀밥·현미밥은 즉석밥으로 사요 (작은·중간·큰 공기)
_BUY_NAMES = {
    "밀 (가루)": "밀가루",
    "전분 (가루)": "전분",
    "파": "대파",
    "쌀밥": "즉석밥",
    "현미밥": "즉석 현미밥",
}
# 마트에서 따로 파는 품종은 그 이름으로 바꿔서 합치지 않아요. ("파_대파" → "대파")
_BUY_VARIETIES = {
    "대파": "대파", "쪽파": "쪽파", "골파": "쪽파", "실파": "쪽파",
    "청양고추": "청양고추", "풋고추": "풋고추", "꽈리고추": "꽈리고추",
    "단호박": "단호박", "애호박": "애호박", "쥬키니": "애호박",
    "방울토마토": "방울토마토", "봄동": "봄동", "적양배추": "적양배추", "자색 양파": "적양파",
    "단감": "단감", "연시": "홍시", "착즙": "주스", "마카로니": "마카로니", "스파게티": "스파게티",
    "칼국수": "칼국수", "난백": "달걀 흰자",
}  # fmt: skip


def buy_label(name: str) -> str:
    """장보기 목록에 쓰는 이름. 이 이름이 같은 재료는 한 줄로 합쳐요."""
    parts = [p.strip() for p in name.split("_") if p.strip()]
    if not parts:
        return name
    if len(parts) > 1 and parts[0].endswith("류"):
        parts = parts[1:]
    head, kept = parts[0], []
    for p in parts[1:]:
        if p in _BUY_VARIETIES:
            label = _BUY_VARIETIES[p]
            head = f"{head} {label}" if label == "주스" else label
        p = _BUY_ALIASES.get(p, p)
        base = re.sub(r"\(.*\)$", "", p).strip()  # "갈비(꽃갈비)" → "갈비"
        base = _BUY_ALIASES.get(base, base)
        if base in _BUY_KEEP and base not in kept:
            kept.append(base)
    label = f"{head} ({', '.join(kept)})" if kept else head
    if "통조림" in parts[1:]:
        # 통조림은 날것과 따로 사요 (꽁치 통조림 ≠ 생꽁치)
        label = f"{label} 통조림"
    return _BUY_NAMES.get(label, label)
