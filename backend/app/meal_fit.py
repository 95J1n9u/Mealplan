"""끼니에 어울리는 메뉴 판정: 아침, 점심 도시락 (명세서: 끼니 틀).

- 아침: 무겁거나 기름진 메뉴(삼겹살, 갈비, 튀김, 라면, 매운 요리, 크림 파스타 등)는 넣지 않아요.
  1인분 지방 30g 이상이거나 700kcal 이상인 메뉴도 빼요.
- 도시락: 싸 가기 어려운 메뉴(국·탕·찌개, 면, 냉국·찬 국물, 죽·스프, 식으면 물이 생기는
  달걀찜·순두부, 소스가 흥건한 중국 요리, 상하기 쉬운 해물)는 넣지 않아요.
  국 역할(soup) 메뉴는 모두 빼요.

메뉴 이름으로 넓게 거르고, 사람이 검수 시트 tags로 바로잡을 수 있어요.
"""

from collections.abc import Iterable

# 검수 시트의 tags에 넣으면 자동 판정보다 우선해요.
TAG_BREAKFAST_OK = "아침추천"
TAG_BREAKFAST_NO = "아침비추천"
TAG_LUNCHBOX_OK = "도시락추천"
TAG_LUNCHBOX_NO = "도시락비추천"

BREAKFAST_NO_WORDS = (
    # 기름진 고기
    "삼겹",
    "갈비",
    "족발",
    "보쌈",
    "곱창",
    "막창",
    "순대",
    "장어",
    "스테이크",
    "웰링턴",
    "샤브샤브",
    "나베",
    # 튀김
    "튀김",
    "탕수",
    "깐풍",
    "강정",
    "까스",
    "가스",
    "커틀릿",
    "칠리",
    "팔보채",
    # 면
    "국수",
    "국시",
    "소면",
    "우동",
    "수제비",
    "옹심이",
    "라면",
    "짜장",
    "짬뽕",
    "파스타",
    "스파게티",
    "라비올리",
    "소바",
    "냉면",
    # 맵고 자극적인 것
    "매운",
    "마라",
    "부대",
    "불닭",
    "떡볶이",
    # 크림·느끼한 것
    "크림",
    "까르보나라",
    "페스토",
    "리소토",
    # 날것
    "회",
)
BREAKFAST_MAX_FAT_G = 30.0
BREAKFAST_MAX_KCAL = 700.0

# 이름이 이것으로 끝나면 국물 요리라 도시락에 안 맞아요 (탕수육처럼 중간에 든 건 괜찮아요).
LUNCHBOX_NO_ENDINGS = ("국", "탕", "찌개", "전골", "죽", "스프", "국시", "냉국", "해장국")
# 국물 요리가 아닌데 위 끝말로 끝나는 이름
LUNCHBOX_ENDING_EXCEPTIONS = ("그라탕",)
LUNCHBOX_NO_WORDS = (
    "국수",
    "라면",
    "우동",
    "소바",
    "냉면",
    "수제비",
    "옹심이",
    "떡국",
    "파스타",
    "스파게티",
    "라비올리",
    "샤브샤브",
    "나베",
    "냉",
    "회",
    # 식으면 물이 생기거나 흐물해지는 것 (데워 먹기 어려운 도시락)
    "달걀찜",
    "계란찜",
    "알찜",
    "순두부",
    "스크램블",
    # 면 요리 (볶음면·짜장면은 불어요)
    "볶음면",
    "짜장",
    "짬뽕",
    # 소스가 흥건하거나 녹말 소스라 식으면 굳는 중국 요리, 대파채에 싸 먹는 요리
    "팔보채",
    "경장육슬",
    "어향",
    "중국식가지",
    "마파",
    "유산슬",
    # 상하기 쉬운 해물 (낙지·오징어·주꾸미·조개)
    "낙지",
    "주꾸미",
    "쭈꾸미",
    "오징어",
    "문어",
    "해물",
    "조개",
    "바지락",
    "홍합",
    "굴무침",
    "굴전",
)


def _compact(name: str) -> str:
    return name.replace(" ", "")


def breakfast_ok(
    name: str, kcal: float | None, fat_g: float | None, tags: Iterable[str] = ()
) -> bool:
    """아침에 넣어도 되는 메뉴인지. kcal·fat_g는 1인분 값이에요."""
    tags = set(tags)
    if TAG_BREAKFAST_NO in tags:
        return False
    if TAG_BREAKFAST_OK in tags:
        return True
    compact = _compact(name)
    if any(word in compact for word in BREAKFAST_NO_WORDS):
        return False
    return (fat_g or 0) < BREAKFAST_MAX_FAT_G and (kcal or 0) < BREAKFAST_MAX_KCAL


def lunchbox_ok(name: str, slot_role: str, tags: Iterable[str] = ()) -> bool:
    """점심 도시락으로 싸 가기 좋은 메뉴인지."""
    tags = set(tags)
    if TAG_LUNCHBOX_NO in tags:
        return False
    if TAG_LUNCHBOX_OK in tags:
        return True
    if slot_role == "soup":
        return False
    compact = _compact(name)
    if compact.endswith(LUNCHBOX_NO_ENDINGS) and not compact.endswith(LUNCHBOX_ENDING_EXCEPTIONS):
        return False
    return not any(word in compact for word in LUNCHBOX_NO_WORDS)
