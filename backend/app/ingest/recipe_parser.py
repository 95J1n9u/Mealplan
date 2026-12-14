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
# 줄 맨 앞에 콜론 없이 붙은 묶음 이름 ("재료 양배추(40g)", "양념 소금 0.5g")
_GROUP_WORD = re.compile(r"^(?:주재료|부재료|재료|양념장|양념|육수|고명|소스)\s+(?=\S)")
# 줄 가운데에서 새 묶음이 시작되는 곳: "[소스소개]", " - 소스 :", "4 소스: 오미자 1g"
_MID_BRACKET = re.compile(r"\s*\[[^\]]*\]\s*")
_MID_DASH = re.compile(r"\s+-\s+(?=\D)")
_MID_LABEL = re.compile(r"(?<=[\d)a-zA-Z가-힣])\s+(?=[^\s:：,()0-9\[\]]{1,15}\s*[:：])")
_QTY_WORDS = ("약간", "적당량", "조금", "적량", "소량")
_HAS_QTY = re.compile(r"\d|" + "|".join(_QTY_WORDS))


def split_parts(text: str | None) -> list[str]:
    """RCP_PARTS_DTLS를 재료 한 줄씩 나눠요. 제목 줄(메뉴 이름, '고명' 등)은 버려요."""
    if not text:
        return []
    items: list[str] = []
    for line in re.split(r"[\r\n]+", _split_mid_sections(text)):
        line = _SECTION_PREFIX.sub("", line).strip()
        line = _GROUP_WORD.sub("", line)
        if not line:
            continue
        pieces = _split_outside_parens(line)
        # 쉼표가 없고 수량도 없는 줄은 제목으로 봐요 ("새우두부계란찜", "고명").
        if len(pieces) == 1 and not _HAS_QTY.search(line):
            continue
        items.extend(p for p in (s.strip(" .·-") for s in pieces) if p)
    return items


def _split_mid_sections(text: str) -> str:
    """줄 가운데의 묶음 표시 앞에서 줄을 바꿔요. 그래야 묶음 이름이 재료 이름에 붙지 않아요."""
    text = _MID_BRACKET.sub("\n", text)
    text = _MID_DASH.sub("\n", text)
    return _MID_LABEL.sub("\n", text)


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

_NUM = r"\d+\+\d+/\d+|\d+\s*/\s*\d+|\d+(?:\.\d+)?(?:\s*[~∼-]\s*\d+(?:\.\d+)?)?"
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
    "cup": "컵",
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
    "공기",
    "단",
    "팩",
    "잎",
}
# food_units가 없을 때 쓰는 부피 기본값 (밀도 1로 가정해 ml ≈ g)
DEFAULT_VOLUME_G = {"큰술": 15.0, "작은술": 5.0, "컵": 200.0}

_PAREN_G = re.compile(r"(\d+(?:\.\d+)?)\s*(?:g|그램)(?![a-zA-Z])")
_PAREN_ML = re.compile(r"(\d+(?:\.\d+)?)\s*(?:ml|mL|㎖|cc)")
_PAREN_COUNT = re.compile(
    rf"(\d+/\d+|\d+(?:\.\d+)?)\s*({'|'.join(sorted(COUNT_UNITS, key=len, reverse=True))})"
)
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
    if "+" in raw:
        whole, frac = raw.split("+", 1)
        return float(whole) + float(Fraction(frac))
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


_UNICODE_FRACTIONS = {"½": "1/2", "⅓": "1/3", "⅔": "2/3", "¼": "1/4", "¾": "3/4", "⅕": "1/5"}


def _normalize_fractions(text: str) -> str:
    """'1½' → '1+1/2', '⅓' → '1/3'."""
    for ch, frac in _UNICODE_FRACTIONS.items():
        text = re.sub(rf"(\d){ch}", rf"\g<1>+{frac}", text).replace(ch, frac)
    # "1과1/2큰술" → "1+1/2큰술"
    return re.sub(r"(\d)\s*과\s*(\d+/\d+)", r"\1+\2", text)


def parse_line(raw: str) -> ParsedLine:
    """'두부 100g', '양파 1/2개(100g)', '간장 1큰술' 같은 한 줄을 해석해요.

    그램은 단위가 g이거나 괄호에 g가 있을 때만 여기서 정해지고, 나머지는 to_grams()에서
    food_units로 바꿔요.
    """
    raw = raw.strip()
    m = _LINE.match(_normalize_fractions(raw))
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
    elif line.qty is None and paren and (pc := _PAREN_COUNT.search(paren)):
        # "달걀(1개)", "새우(대하, 3마리)"처럼 개수가 괄호 안에만 있으면 그 개수를 써요.
        line.qty, line.unit = parse_qty(pc.group(1)), pc.group(2)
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


PINCH_NOTE = "약간 → 기본 g"
BARE_G_NOTE = "단위 없는 숫자 → g"


def bare_numbers_are_grams(lines: list[ParsedLine]) -> bool:
    """'양파 15, 간장 4'처럼 단위 없이 숫자만 적은 레시피인지 봐요.

    숫자가 있는 줄 중 3줄 이상이고 절반 넘게 단위가 없으면, 그 숫자를 g으로 읽어요
    (식약처 레시피 일부가 g을 빼고 적어요). 이렇게 읽은 줄은 메모를 남기고 열량 대조로 확인해요.
    """
    with_qty = [ln for ln in lines if ln.qty is not None and ln.grams is None]
    bare = [ln for ln in with_qty if ln.unit is None]
    return len(bare) >= 3 and len(bare) * 2 > len(with_qty)


def to_grams(
    line: ParsedLine, food_units: dict[str, float], pinch_g: float | None = None
) -> tuple[float | None, str | None]:
    """그램이 아직 없으면 food_units(해당 재료의 단위→g)로 바꿔요. (그램, 메모)

    수량이 없는 줄("소금 약간")은 pinch_g(data/pinch_grams.csv)가 있을 때만 그 값을 써요.
    """
    if line.grams is not None:
        return line.grams, line.note
    if line.qty is None:
        if pinch_g is not None:
            return pinch_g, PINCH_NOTE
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
    method: str  # exact / alias / token / similar
    # 동의어 표에서 "영양 계산 제외"로 적은 재료면 False (국물용 멸치 등)
    in_nutrition: bool = True


# 재료명 단계 중 이런 말이 들어 있으면 "기본 재료"가 아니라서 뒤로 미뤄요.
_PROCESSED_WORDS = (
    "말린", "분말", "가루", "절여", "젓갈", "통조림", "튀긴", "훈제", "볶은", "구운", "삶은",
    "찐것", "데친", "조린", "염장", "발효", "건조", "농축", "냉동",
)  # fmt: skip
# 몸통·살이 아닌 부위 (생선 알, 새우 껍질, 미역 귀 등)도 뒤로 미뤄요.
_PART_WORDS = (
    "알", "내장", "껍질", "귀", "뿌리", "줄기", "머리", "뼈", "잎", "싹", "순",
    "난백", "난황", "목",
)  # fmt: skip
# 재료 종류가 아니라 상태·형태를 나타내는 단계는 찾기 열쇠로 쓰지 않아요 ('타임_ 가루'의 '가루').
_GENERIC_TOKENS = {
    "가루", "생것", "말린것", "삶은것", "데친것", "찐것", "구운것", "볶은것", "분말화한것",
    "전체", "육", "대표", "평균", "기타",
}  # fmt: skip
_MONTH = re.compile(r"\d+월")


def name_tokens(food_name: str) -> list[str]:
    """식약처 재료명 '파_대파_생것' → ['파', '대파', '생것'] (괄호 설명은 뺌)."""
    parts = re.split(r"[_,]", food_name)
    return [t for t in (re.sub(r"\([^)]*\)", "", p).strip() for p in parts) if t]


def base_name(food_name: str) -> str:
    """대표 이름 (첫 단계): '두부, 부침용' → '두부', '양파_생것' → '양파'."""
    tokens = name_tokens(food_name)
    return tokens[0] if tokens else food_name.strip()


def _preference(food_name: str, query_words: list[str]) -> tuple[float, int]:
    """작을수록 기본 재료에 가까워요: 생것·대표·평균 우선, 가공·특정 월 뒤로."""
    score = 0.0
    if "생것" not in food_name:
        score += 1
    score += 2 * sum(1 for w in _PROCESSED_WORDS if w in food_name and w not in query_words)
    tokens = name_tokens(food_name)
    score += 2 * sum(1 for t in tokens[1:] if t in _PART_WORDS and t not in query_words)
    if "육" in tokens[1:]:
        score -= 0.5
    if "대표" in food_name or "평균" in food_name:
        score -= 0.5
    if _MONTH.search(food_name):
        score += 0.5
    # 요리 이름에 들어 있는 다른 단어(부위 등)가 재료명에 있으면 우선
    score -= 1.5 * sum(1 for w in query_words if w and w in food_name)
    return score, len(food_name)


@dataclass
class FoodMatcher:
    """정확 일치 → 동의어 표 → 이름 단계(앞 두 단계) → 문자 유사도 순서로 맞춰요."""

    foods: dict[int, str]
    aliases: dict[str, str] = field(default_factory=dict)
    # 이 동의어로 맞춘 재료는 영양 계산에서 빼요 (food_aliases.csv의 nutrition=제외)
    no_nutrition: set[str] = field(default_factory=set)
    similarity_cutoff: float = 0.8

    def __post_init__(self) -> None:
        self._exact: dict[str, int] = {}
        self._token: dict[str, list[int]] = {}
        for food_id in sorted(self.foods):
            name = self.foods[food_id]
            self._exact.setdefault(name, food_id)
            for token in name_tokens(name)[:2]:
                if token not in _GENERIC_TOKENS:
                    self._token.setdefault(token, []).append(food_id)
        self._token_keys = [k for k in self._token if len(k) >= 2]
        self._suffix_keys = sorted(self._token_keys, key=len, reverse=True)
        self._cache: dict[str, FoodMatch | None] = {}

    def match(self, name: str) -> FoodMatch | None:
        if name not in self._cache:
            self._cache[name] = self._match(name.strip())
        return self._cache[name]

    def _match(self, name: str) -> FoodMatch | None:
        if not name:
            return None
        if name in self._exact:
            return self._found(self._exact[name], "exact")
        if name in self.aliases:
            target = self.aliases[name]
            eaten = name not in self.no_nutrition
            if target in self._exact:
                return self._found(self._exact[target], "alias", eaten)
            picked = self._best_for_token(target, [])
            if picked is not None:
                return self._found(picked, "alias", eaten)
        words = name.split()
        compact = name.replace(" ", "")
        if compact in self._exact:
            return self._found(self._exact[compact], "exact")
        # '[양념장] 다진파'처럼 앞에 묶음 이름이 붙은 줄은 마지막 낱말로 찾아요.
        last = words[-1].strip("[]()") if len(words) > 1 else ""
        if last and (last in self._exact or last in self.aliases):
            return self._match(last)
        # '돼지고기 앞다리살' → '돼지고기'로 찾고 '앞다리'가 든 재료를 우선
        for i, head in enumerate([compact, *words[:1], *words[-1:]]):
            others = [w.rstrip("살") for w in words if w != head] if i else []
            picked = self._best_for_token(head, others)
            if picked is not None:
                return self._found(picked, "token")
        # '조선부추' → '부추', '멸치액젓' → '액젓'처럼 꾸밈말을 뗀 이름 (사람 확인 필요)
        for key in self._suffix_keys:
            if len(compact) > len(key) and compact.endswith(key):
                picked = self._best_for_token(key, [])
                if picked is not None:
                    return self._found(picked, "similar")
        close = difflib.get_close_matches(
            compact, self._token_keys, n=1, cutoff=self.similarity_cutoff
        )
        if close:
            picked = self._best_for_token(close[0], [])
            if picked is not None:
                return self._found(picked, "similar")
        return None

    def _best_for_token(self, token: str, query_words: list[str]) -> int | None:
        ids = self._token.get(token)
        if not ids:
            return None
        return min(ids, key=lambda fid: (_preference(self.foods[fid], query_words), fid))

    def _found(self, food_id: int, method: str, in_nutrition: bool = True) -> FoodMatch:
        return FoodMatch(
            food_id=food_id,
            food_name=self.foods[food_id],
            method=method,
            in_nutrition=in_nutrition,
        )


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


def load_alias_exclusions(path: Path) -> set[str]:
    """food_aliases.csv에서 nutrition 열이 "제외"인 동의어 (장보기에만 쓰는 재료)."""
    if not path.exists():
        return set()
    with path.open(encoding="utf-8-sig", newline="") as f:
        return {
            row["alias"].strip()
            for row in csv.DictReader(f)
            if row.get("alias") and (row.get("nutrition") or "").strip() == "제외"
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


# 메뉴 이름으로 분류(cuisine)를 추정해요. 식약처 레시피에는 나라 구분이 없어서 쓰는 초안이고,
# 검수할 때 사람이 고쳐요. 위에서부터 먼저 걸리는 쪽으로 정해요.
_CUISINE_KEYWORDS: tuple[tuple[str, tuple[str, ...]], ...] = (
    (
        "other",
        (
            "팟타이",
            "쌀국수",
            "나시고랭",
            "똠얌",
            "타코",
            "부리또",
            "퀘사디아",
            "또띠아",
            "토르티야",
            "그린커리",
            "레드커리",
            "인도커리",
            "월남쌈",
        ),
    ),
    (
        "chinese",
        (
            "중국식",
            "짜장",
            "짬뽕",
            "탕수",
            "마파",
            "깐풍",
            "유린기",
            "양장피",
            "동파육",
            "팔보채",
            "고추잡채",
            "꿔바로우",
            "딤섬",
            "멘보샤",
            "칠리새우",
            "중화",
        ),
    ),
    (
        "japanese",
        (
            "일본식",
            "초밥",
            "스시",
            "돈부리",
            "규동",
            "가츠",
            "우동",
            "소바",
            "라멘",
            "데리야끼",
            "오코노미",
            "타코야끼",
            "미소",
            "사시미",
            "샤브샤브",
            "오니기리",
            "일식",
        ),
    ),
    (
        "western",
        (
            "서양식",
            "이탈리아",
            "리소토",
            "샐러드",
            "스프",
            "수프",
            "파스타",
            "스파게티",
            "리조또",
            "피자",
            "그라탕",
            "스테이크",
            "폭찹",
            "코울슬로",
            "샌드위치",
            "버거",
            "오믈렛",
            "푸딩",
            "라떼",
            "머핀",
            "쿠키",
            "케이크",
            "파이",
            "타르트",
            "브루스케타",
            "카나페",
            "라자냐",
            "뇨끼",
            "토마토소스",
            "크림소스",
            "스무디",
            "요거트",
        ),
    ),
)


def guess_cuisine(dish_name: str) -> str:
    """메뉴 이름에 든 낱말로 분류를 골라요. 어느 낱말도 없으면 korean."""
    name = dish_name.replace(" ", "")
    for cuisine, words in _CUISINE_KEYWORDS:
        if any(w in name for w in words):
            return cuisine
    return "korean"


def load_pinch_grams(path: Path) -> dict[str, float]:
    """양념을 "약간"이라고만 적었을 때 쓸 기본 g (재료 이름 → g)."""
    if not path.exists():
        return {}
    with path.open(encoding="utf-8-sig", newline="") as f:
        return {
            r["name_ko"].strip(): float(r["grams"]) for r in csv.DictReader(f) if r.get("name_ko")
        }


_SERVINGS = re.compile(r"(\d+)\s*인분")


def servings_in_parts(text: str | None) -> int:
    """재료 문자열에 "[ 2인분 ]"처럼 적힌 인분 수. 없거나 이상하면 1."""
    m = _SERVINGS.search(text or "")
    n = int(m.group(1)) if m else 1
    return n if 1 <= n <= 10 else 1
