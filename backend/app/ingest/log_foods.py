"""식약처 '전국통합식품영양성분정보' 가공식품·음식 표준데이터 CSV → log_foods 행.

원재료 CSV(foods_csv)와 열 이름이 같아서 열 찾기·숫자 읽기는 그 모듈 것을 써요.
"""

import re
from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path

from app.ingest.foods_csv import open_csv, parse_number

COLUMNS = {
    "code": "식품코드",
    "name_ko": "식품명",
    "category": "대표식품명",
    "group": "식품대분류명",
    "basis": "영양성분함량기준량",
    "kcal": "에너지(kcal)",
    "protein": "단백질(g)",
    "carb": "탄수화물(g)",
    "fat": "지방(g)",
    "sugar": "당류(g)",
    "sodium": "나트륨(mg)",
    "serving": "1회 섭취참고량",
    "weight": "식품중량",
    "maker": "제조사명",
    "seller": "유통업체명",
}
EMPTY = ("", "해당없음", "-")


@dataclass
class LogFoodRow:
    code: str
    kind: str
    name_ko: str
    category: str | None
    food_group: str | None
    maker: str | None
    basis: str
    kcal: float | None
    protein: float | None
    carb: float | None
    fat: float | None
    sugar: float | None
    sodium_mg: float | None
    serving_g: float | None
    package_g: float | None


def parse_amount(raw: str | None) -> float | None:
    """'30g', '250ml(g)', '1,000g' → 숫자. 'kg'·'L'은 1000을 곱해요. 단위가 없으면('1개') None."""
    if not raw:
        return None
    m = re.search(r"(\d+(?:\.\d+)?)\s*(kg|g|ml|mL|l|L)", raw.replace(",", ""))
    if not m:
        return None
    value = float(m.group(1))
    if m.group(2) in ("kg", "l", "L"):
        value *= 1000
    return value if value > 0 else None


def _text(raw: str | None) -> str | None:
    value = (raw or "").strip()
    return None if value in EMPTY else value


def iter_log_food_rows(path: Path, kind: str) -> Iterator[LogFoodRow]:
    for r in open_csv(path):
        code = _text(r.get(COLUMNS["code"]))
        name = _text(r.get(COLUMNS["name_ko"]))
        kcal = parse_number(r.get(COLUMNS["kcal"]))
        if not code or not name or kcal is None:
            continue
        basis = (r.get(COLUMNS["basis"]) or "100g").strip().lower() or "100g"
        yield LogFoodRow(
            code=code,
            kind=kind,
            name_ko=name[:200],
            category=_text(r.get(COLUMNS["category"])),
            food_group=_text(r.get(COLUMNS["group"])),
            maker=(_text(r.get(COLUMNS["maker"])) or _text(r.get(COLUMNS["seller"])) or None),
            basis=basis[:8],
            kcal=kcal,
            protein=parse_number(r.get(COLUMNS["protein"])),
            carb=parse_number(r.get(COLUMNS["carb"])),
            fat=parse_number(r.get(COLUMNS["fat"])),
            sugar=parse_number(r.get(COLUMNS["sugar"])),
            sodium_mg=parse_number(r.get(COLUMNS["sodium"])),
            serving_g=parse_amount(r.get(COLUMNS["serving"])),
            package_g=parse_amount(r.get(COLUMNS["weight"])),
        )
