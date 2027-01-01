"""싫어하는 재료를 품종·손질 상태와 상관없이 한 가지로 묶어요.

식약처 재료 표는 같은 오이도 품종마다 줄이 따로예요 (오이_개량종, 오이_취청 …). 사용자가 "오이"를
싫어한다고 하면 어느 줄을 골랐든 오이가 든 메뉴를 모두 빼야 해요 (2027-01-01 가상 사용자
점검에서 발견: "오이 (개량종)"을 골랐더니 오이_취청을 쓰는 오이무침이 나왔어요).

프로필에는 번호(dislike_food_ids)만 저장해요. 번호의 뜻:
- 0보다 크면: 그 재료와 같은 것 전부 (오이 아무 품종, 애호박, 닭고기 가슴)
- 0보다 작으면: 그 재료가 든 큰 무리 전부 (-돼지고기 삼겹살 → 돼지고기 전체)
- BROAD_BASE보다 작으면: 이름이 여러 가지인 넓은 무리 (버섯 전체, 생선 전체, 조개 전체)
"""

from collections import defaultdict
from collections.abc import Callable, Iterable, Mapping
from dataclasses import dataclass

from app.display import buy_label
from app.name_search import norm_name

BROAD_BASE = -1_000_000

# 부위마다 따로 사는 고기: "삼겹살만 싫어요"를 고를 수 있게 부위를 남겨요
_MEATS = {"돼지고기", "소고기", "닭고기", "오리고기"}
# 이름이 다른 여러 가지가 한 분류에 든 것은 하나씩 (낙지만 싫어요)
_MIXED_CLASSES = {"문어류", "미역류"}
_CLASS_NAMES = {"다랑어류": "참치", "장어류": "장어"}
_HEAD_NAMES = {"참치통조림": "참치", "쇠고기": "소고기"}
# 같은 것으로 볼 이름, 더 쉬운 이름
_SAME = {
    "들깨 (잎)": "깻잎",
    "호박 (잎)": "호박잎",
    "달걀 흰자": "달걀",
    "큰느타리버섯(새송이버섯)": "새송이버섯",
    "파프리카(착색단고추)": "파프리카",
    "콩(대두)": "콩",
}
_FISH = {
    "고등어", "삼치", "연어", "갈치", "조기", "가자미", "대구", "명태", "동태",
    "북어", "꽁치", "병어", "민어", "임연수어", "메기", "장어", "넙치", "아귀",
    "참치", "전갱이", "방어", "도다리", "돔", "농어", "우럭", "볼락", "복",
    "서대", "송어", "숭어", "코다리", "황태",
}  # fmt: skip
_SHELLFISH = {
    "홍합", "바지락", "백합", "굴", "전복", "소라", "키조개", "꼬막", "가리비",
    "대합", "재첩", "골뱅이", "큰구슬우렁이(골뱅이)", "큰논우렁이", "모시조개",
    "맛조개", "다슬기",
}  # fmt: skip
_BROAD: tuple[tuple[str, Callable[[str], bool]], ...] = (
    ("버섯", lambda head: "버섯" in head),
    ("생선", lambda head: head in _FISH),
    ("조개", lambda head: head in _SHELLFISH),
)
# 찾을 때 쓰는 말 → 우리 이름
_QUERY_ALIASES = {"계란": "달걀", "쇠고기": "소고기", "한우": "소고기", "물고기": "생선"}


def head_of(name: str) -> str:
    """큰 무리 이름: 새우류_흰다리새우 → 새우, 돼지고기_삼겹살 → 돼지고기.

    젓갈은 양념으로 조금 쓰여서 따로 둬요 (새우가 싫어도 새우젓 넣은 계란찜은 먹는 사람이 많아요.
    알레르기는 이것과 상관없이 모두 막아요).
    """
    first = name.split("_")[0].strip()
    if "젓갈" in name:
        return f"{first.removesuffix('류')} 젓갈"
    if first in _CLASS_NAMES:
        return _CLASS_NAMES[first]
    if first.endswith("류") and len(first) > 1 and "_" in name:
        first = first[:-1]
    return _HEAD_NAMES.get(first, first)


def kind_of(name: str) -> str:
    """같은 재료로 볼 이름: 오이_취청_생것·오이_개량종_생것 → 오이, 호박_애호박 → 애호박."""
    first = name.split("_")[0].strip()
    head = head_of(name)
    if head.endswith(" 젓갈"):
        return head
    label = buy_label(name)
    if label in _SAME:
        return _SAME[label]
    if head in _MEATS:
        return label
    if first.endswith("류") and "_" in name and first not in _MIXED_CLASSES:
        return head
    plain = label.split(" (")[0].removesuffix(" 통조림")
    return _SAME.get(plain, _HEAD_NAMES.get(plain, plain))


@dataclass(frozen=True)
class FoodChoice:
    """싫어하는 재료 찾기 결과 한 줄."""

    id: int
    name: str


def expand_ids(ids: Iterable[int], names: Mapping[int, str]) -> set[int]:
    """저장한 번호 → 식단에서 뺄 재료 번호 전부. names: 재료 번호 → 식약처 이름."""
    kinds, heads, out = set(), set(), set()
    broad = []
    for i in ids:
        if i <= BROAD_BASE:
            no = BROAD_BASE - i
            if no < len(_BROAD):
                broad.append(_BROAD[no][1])
        elif (name := names.get(abs(i))) is None:
            continue
        elif i < 0:
            heads.add(head_of(name))
        else:
            out.add(i)
            kinds.add(kind_of(name))
    for food_id, name in names.items():
        head = head_of(name)
        if head in heads or kind_of(name) in kinds or any(match(head) for match in broad):
            out.add(food_id)
    return out


def dislikes_menu(
    ids: Iterable[int], names: Mapping[int, str], menu: str, foods: Iterable[str]
) -> bool:
    """재료 번호가 없는 외식 메뉴(이름과 주재료 낱말만 있음)에 싫어하는 재료가 들었는지."""
    words = set(foods)
    for i in ids:
        if i <= BROAD_BASE:
            no = BROAD_BASE - i
            if no < len(_BROAD):
                word, match = _BROAD[no]
                if word in words or any(match(w) for w in words):
                    return True
        elif (name := names.get(abs(i))) is None:
            continue
        elif i < 0:
            if head_of(name) in words:
                return True
        else:
            # 부위까지 고른 고기(돼지고기 (삼겹살))는 이름에 그 부위가 나오는 메뉴만 빼요
            kind, _, part = kind_of(name).partition(" (")
            part = part.rstrip(")")
            if part in menu if part else kind in words:
                return True
    return False


def choice_name(i: int, names: Mapping[int, str]) -> str | None:
    """저장한 번호를 화면에 보여줄 이름으로."""
    if i <= BROAD_BASE:
        no = BROAD_BASE - i
        return f"{_BROAD[no][0]} 전체" if no < len(_BROAD) else None
    name = names.get(abs(i))
    if name is None:
        return None
    return f"{head_of(name)} 전체" if i < 0 else kind_of(name)


def search_choices(
    query: str, names: Mapping[int, str], used: Mapping[int, int], limit: int = 20
) -> list[FoodChoice]:
    """싫어하는 재료 찾기: 품종마다 말고 재료마다 한 줄. 메뉴에 쓰는 재료를 먼저 보여줘요.

    used: 재료 번호 → 그 재료가 든 메뉴 수. 메뉴에 안 쓰는 재료는 골라도 달라지는 게 없어서,
    쓰는 재료가 하나도 없을 때만 보여줘요.
    """
    q = norm_name(query)
    q = _QUERY_ALIASES.get(q, q)
    if not q:
        return []
    kinds: dict[str, list[int]] = defaultdict(list)
    heads: dict[str, dict[str, int]] = defaultdict(dict)
    counts: dict[str, int] = defaultdict(int)
    for food_id in sorted(names):
        kind, head = kind_of(names[food_id]), head_of(names[food_id])
        kinds[kind].append(food_id)
        counts[kind] += used.get(food_id, 0)
        heads[head].setdefault(kind, food_id)

    def rank(name: str) -> int:
        n = norm_name(name)
        return 0 if n == q else 1 if n.startswith(q) else 2 if n.endswith(q) else 3

    any_used = any(counts[k] for k in kinds if q in norm_name(k))
    rows: list[tuple[tuple, FoodChoice]] = []
    for no, (word, _) in enumerate(_BROAD):
        if word.startswith(q) or q == f"{word}전체":
            rows.append(((-1, 0, word), FoodChoice(BROAD_BASE - no, f"{word} 전체")))
    hidden: set[str] = set()
    inside: set[str] = set()  # 찾은 이름이 무리 이름이면 그 안의 것을 먼저 (파 → 대파, 쪽파)
    for head, members in heads.items():
        shown = [k for k in members if counts[k] or not any_used]
        if len(shown) > 1 and q in norm_name(head):
            # "돼지고기 전체"가 있으면 부위를 안 적은 "돼지고기" 줄은 헷갈려서 빼요
            hidden.add(head)
            if norm_name(head) == q:
                inside |= set(members)
            total = sum(counts[k] for k in shown)
            rows.append(
                (
                    (rank(head), 0, -total, head),
                    FoodChoice(-min(members.values()), f"{head} 전체"),
                )
            )
    for kind, ids in kinds.items():
        if kind in hidden or (any_used and not counts[kind]):
            continue
        if kind not in inside and q not in norm_name(kind):
            continue
        order = (0 if kind in inside else rank(kind), 1, -counts[kind], kind)
        rows.append((order, FoodChoice(ids[0], kind)))
    rows.sort(key=lambda r: r[0])
    return [c for _, c in rows[:limit]]
