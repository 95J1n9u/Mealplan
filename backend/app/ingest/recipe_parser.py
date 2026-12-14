"""식약처 조리식품 레시피 DB(COOKRCP01) 가공.

RCP_PARTS_DTLS 재료 문자열을 "재료명 수량단위"로 쪼개고, foods와 맞추고, 그램으로 바꿔요.
DB 없이 돌아가는 순수 함수만 두고, DB 저장은 app/ingest/loaders.py가 맡아요.
"""

import csv
import difflib
import re
from dataclasses import dataclass, field
from fractions import Fraction
from pathlib import Path

# ── 1. 재료 문자열 쪼개기 ───────────────────────────────────────────────

_SECTION_PREFIX = re.compile(
    r"^\s*[●•·○■□◆◇▶▷※\-\*]*\s*(?:\[[^\]]*\]\s*|[^:：,()0-9]{1,15}\s*[:：]\s*)"
)
_QTY_WORDS = ("약간", "적당량", "조금", "적량", "소량")
_HAS_QTY = re.compile(r"\d|" + "|".join(_QTY_WORDS))


def split_parts(text: str | None) -> list[str]:
    """RCP_PARTS_DTLS를 재료 한 줄씩 나눠요. 제목 줄(메뉴 이름, '고명' 등)은 버려요."""
    if not text:
        return []
    items: list[str] = []
    for line in re.split(r"[\r\n]+", text):
        line = _SECTION_PREFIX.sub("", line).strip()
        if not line:
            continue
        pieces = _split_outside_parens(line)
        # 쉼표가 없고 수량도 없는 줄은 제목으로 봐요 ("새우두부계란찜", "고명").
        if len(pieces) == 1 and not _HAS_QTY.search(line):
            continue
        items.extend(p for p in (s.strip(" .·-") for s in pieces) if p)
    return items


def _split_outside_parens(line: str) -> list[str]:
    parts, depth, buf = [], 0, []
    for ch in line:
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth = max(0, depth - 1)
        if ch in ",，" and depth == 0:
            parts.append("".join(buf))
            buf = []
        else:
            buf.append(ch)
    parts.append("".join(buf))
    return parts


# ── 2. 한 줄 해석 ──────────────────────────────────────────────────────

_NUM = r"\d+\s*/\s*\d+|\d+(?:\.\d+)?(?:\s*[~∼-]\s*\d+(?:\.\d+)?)?"
_LINE = re.compile(
    rf"^(?P<name>.+?)\s*"
    rf"(?:(?P<qty>{_NUM}|{'|'.join(_QTY_WORDS)})\s*(?P<unit>[a-zA-Z가-힣㎖㎎ℓ]*))?\s*"
    rf"(?:\((?P<paren>[^)]*)\))?\s*$"
)

GRAM_UNITS = {"g", "G", "그램", "gr"}
KG_UNITS = {"kg", "KG", "Kg"}
ML_UNITS = {"ml", "mL", "ML", "㎖", "cc", "CC"}
L_UNITS = {"l", "L", "ℓ", "리터"}
SPOON_UNITS = {
    "큰술": "큰술",
    "T": "큰술",
    "Ts": "큰술",
    "스푼": "큰술",
    "숟가락": "큰술",
    "큰스푼": "큰술",
    "작은술": "작은술",
    "t": "작은술",
    "ts": "작은술",
    "티스푼": "작은술",
    "작은스푼": "작은술",
    "컵": "컵",
    "종이컵": "컵",
    "줌": "줌",
}
COUNT_UNITS = {
    "개",
    "모",
    "마리",
    "쪽",
    "알",
    "장",
    "대",
    "송이",
    "뿌리",
    "톨",
    "줄기",
    "포기",
    "통",
    "봉",
    "봉지",
    "조각",
    "토막",
    "개입",
    "캔",
}
# food_units가 없을 때 쓰는 부피 기본값 (밀도 1로 가정해 ml ≈ g)
DEFAULT_VOLUME_G = {"큰술": 15.0, "작은술": 5.0, "컵": 200.0}

_PAREN_G = re.compile(r"(\d+(?:\.\d+)?)\s*(?:g|그램)(?![a-zA-Z])")
_PAREN_ML = re.compile(r"(\d+(?:\.\d+)?)\s*(?:ml|mL|㎖|cc)")
_NAME_MODIFIERS = (
    "다진",
    "채 썬",
    "채썬",
    "썬",
    "삶은",
    "데친",
    "냉동",
    "손질한",
    "손질된",
    "깐",
    "볶은",
    "불린",
    "말린",
    "익힌",
    "곱게 간",
    "간",
)


@dataclass
class ParsedLine:
    raw: str
    name: str
    qty: float | None = None
    unit: str | None = None
    paren: str | None = None
    grams: float | None = None
    note: str | None = None


def parse_qty(raw: str | None) -> float | None:
    if not raw or raw in _QTY_WORDS:
        return None
    raw = raw.replace(" ", "")
    if "/" in raw:
        return float(Fraction(raw))
    range_match = re.match(r"(\d+(?:\.\d+)?)[~∼-](\d+(?:\.\d+)?)", raw)
    if range_match:
        return (float(range_match.group(1)) + float(range_match.group(2))) / 2
    return float(raw)


def clean_name(name: str) -> str:
    """'다진 마늘' → '마늘'처럼 손질 표현과 괄호를 빼요."""
    name = re.sub(r"\([^)]*\)", "", name).strip()
    for mod in sorted(_NAME_MODIFIERS, key=len, reverse=True):
        if name.startswith(mod + " "):
            name = name[len(mod) :].strip()
            break
    return name


def parse_line(raw: str) -> ParsedLine:
    """'두부 100g', '양파 1/2개(100g)', '간장 1큰술' 같은 한 줄을 해석해요.

    그램은 단위가 g이거나 괄호에 g가 있을 때만 여기서 정해지고, 나머지는 to_grams()에서
    food_units로 바꿔요.
    """
    raw = raw.strip()
    m = _LINE.match(raw)
    if not m:
        return ParsedLine(raw=raw, name=clean_name(raw), note="해석 실패")
    name = clean_name(m.group("name"))
    qty_raw = m.group("qty")
    unit = (m.group("unit") or "").strip() or None
    paren = m.group("paren")
    line = ParsedLine(raw=raw, name=name, qty=parse_qty(qty_raw), unit=unit, paren=paren)

    if qty_raw in _QTY_WORDS:
        line.note = "수량 없음"
        return line
    if line.qty is not None and unit in GRAM_UNITS:
        line.grams = line.qty
    elif line.qty is not None and unit in KG_UNITS:
        line.grams = line.qty * 1000
    elif paren and (pg := _PAREN_G.search(paren)):
        line.grams = float(pg.group(1))
    elif line.qty is not None and unit in ML_UNITS:
        line.grams = line.qty
        line.note = "부피 환산(밀도 1 가정)"
    elif line.qty is not None and unit in L_UNITS:
        line.grams = line.qty * 1000
        line.note = "부피 환산(밀도 1 가정)"
    elif paren and (pm := _PAREN_ML.search(paren)):
        line.grams = float(pm.group(1))
        line.note = "부피 환산(밀도 1 가정)"
    if line.grams is not None:
        line.grams = round(line.grams, 1)
    return line


def unit_key(unit: str | None) -> str | None:
    """레시피 단위를 food_units.unit 값(개·큰술·작은술·컵·줌·g)으로 바꿔요."""
    if unit is None:
        return None
    if unit in SPOON_UNITS:
        return SPOON_UNITS[unit]
    if unit in COUNT_UNITS:
        return "개"
    return None


def to_grams(line: ParsedLine, food_units: dict[str, float]) -> tuple[float | None, str | None]:
    """그램이 아직 없으면 food_units(해당 재료의 단위→g)로 바꿔요. (그램, 메모)"""
    if line.grams is not None:
        return line.grams, line.note
    if line.qty is None:
        return None, line.note or "수량 없음"
    key = unit_key(line.unit)
    if key and key in food_units:
        return round(line.qty * food_units[key], 1), None
    if key in DEFAULT_VOLUME_G:
        return round(line.qty * DEFAULT_VOLUME_G[key], 1), "기본 부피 환산(밀도 1 가정)"
    return None, f"단위 환산 없음({line.unit or '단위 없음'})"


# ── 3. foods와 맞추기 ──────────────────────────────────────────────────


@dataclass(frozen=True)
class FoodMatch:
    food_id: int
    food_name: str
    method: str  # exact / alias / base / similar


@dataclass
class FoodMatcher:
    """정확 일치 → 동의어 표 → 대표 이름 → 문자 유사도 순서로 맞춰요."""

    foods: dict[int, str]
    aliases: dict[str, str] = field(default_factory=dict)
    similarity_cutoff: float = 0.75

    def __post_init__(self) -> None:
        self._exact: dict[str, int] = {}
        self._base: dict[str, int] = {}
        for food_id in sorted(self.foods):
            name = self.foods[food_id]
            self._exact.setdefault(name, food_id)
            base = base_name(name)
            current = self._base.get(base)
            # 같은 대표 이름이 여럿이면 가장 짧은(가장 일반적인) 이름을 써요.
            if current is None or len(name) < len(self.foods[current]):
                self._base[base] = food_id
        self._base_names = list(self._base)
        self._cache: dict[str, FoodMatch | None] = {}

    def match(self, name: str) -> FoodMatch | None:
        if name in self._cache:
            return self._cache[name]
        result = self._match(name)
        self._cache[name] = result
        return result

    def _match(self, name: str) -> FoodMatch | None:
        if name in self._exact:
            return self._found(self._exact[name], "exact")
        if name in self.aliases:
            target = self.aliases[name]
            food_id = self._exact.get(target) or self._base.get(base_name(target))
            if food_id is not None:
                return self._found(food_id, "alias")
        if name in self._base:
            return self._found(self._base[name], "base")
        close = difflib.get_close_matches(
            name, self._base_names, n=1, cutoff=self.similarity_cutoff
        )
        if close:
            return self._found(self._base[close[0]], "similar")
        return None

    def _found(self, food_id: int, method: str) -> FoodMatch:
        return FoodMatch(food_id=food_id, food_name=self.foods[food_id], method=method)


def base_name(food_name: str) -> str:
    """식약처 재료명 '두부, 부침용' → '두부'."""
    return food_name.split(",")[0].strip()


def load_aliases(path: Path) -> dict[str, str]:
    """data/food_aliases.csv (alias,name_ko)."""
    if not path.exists():
        return {}
    with path.open(encoding="utf-8-sig", newline="") as f:
        return {
            row["alias"].strip(): row["name_ko"].strip()
            for row in csv.DictReader(f)
            if row.get("alias") and row.get("name_ko")
        }


# ── 4. 메뉴 단위 정보 ─────────────────────────────────────────────────


def slot_role_for(rcp_pat2: str | None, protein_kcal_ratio: float | None) -> str | None:
    """RCP_PAT2로 역할을 정해요. 반찬은 단백질 열량 비율 25% 이상이면 main."""
    pat = (rcp_pat2 or "").strip()
    if pat == "밥":
        return "staple"
    if pat == "일품":
        return "one_dish"
    if "국" in pat or "찌개" in pat:
        return "soup"
    if pat == "후식":
        return "snack"
    if pat == "반찬":
        if protein_kcal_ratio is None:
            return "side"
        return "main" if protein_kcal_ratio >= 0.25 else "side"
    return None


def parse_tags(hash_tag: str | None) -> list[str]:
    if not hash_tag:
        return []
    tags = [t.strip().lstrip("#") for t in re.split(r"[,#\s]+", hash_tag)]
    return [t for t in dict.fromkeys(tags) if t]


_STEP_ARTIFACT = re.compile(r"(?<=[.!?。)])\s*[a-z]$")
_STEP_NUMBER = re.compile(r"^\s*\d+\s*[.)]\s*")


def clean_step(text: str | None) -> str | None:
    """'1. 두부를 썬다.a' → '두부를 썬다.' (원본 끝의 영문 한 글자 찌꺼기 제거)"""
    if not text or not text.strip():
        return None
    text = _STEP_NUMBER.sub("", text.strip())
    text = _STEP_ARTIFACT.sub("", text).strip()
    return text or None


def recipe_steps(row: dict[str, str]) -> list[str]:
    """MANUAL01~MANUAL20의 글만 가져와요. 사진(MANUAL_IMG)은 쓰지 않아요 (CLAUDE.md 규칙 7)."""
    steps = []
    for i in range(1, 21):
        step = clean_step(row.get(f"MANUAL{i:02d}"))
        if step:
            steps.append(step)
    return steps


def number_or_none(raw: str | None) -> float | None:
    if raw is None:
        return None
    try:
        value = float(str(raw).strip())
    except ValueError:
        return None
    return value if value > 0 else None
