"""식약처 '전국통합식품영양성분정보(원재료성 식품) 표준데이터' CSV 읽기.

열 이름은 내려받은 파일마다 조금씩 다를 수 있어서 후보 목록으로 찾아요.
처음 쓸 때는 `import_foods.py --show-columns`로 실제 열 이름을 확인하세요.
"""

import csv
import re
from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path

from app.allergens import guess_allergens

# 필드 → 열 이름 후보 (공백은 무시하고 비교)
COLUMN_CANDIDATES: dict[str, tuple[str, ...]] = {
    "mfds_code": ("식품코드",),
    "name_ko": ("식품명",),
    "group": ("식품대분류명", "식품대분류"),
    "basis": ("영양성분함량기준량", "영양성분기준량"),
    "kcal": ("에너지(kcal)", "에너지(㎉)", "열량(kcal)"),
    "protein": ("단백질(g)",),
    "fat": ("지방(g)",),
    "carb": ("탄수화물(g)",),
    "sugar": ("당류(g)", "총당류(g)"),
    "sodium": ("나트륨(mg)",),
    "base_date": ("데이터기준일자",),
}
REQUIRED = ("mfds_code", "name_ko", "kcal", "protein", "fat", "carb")

# 식품대분류 → 장보기 매대. 앞에서부터 처음 맞는 규칙을 써요.
AISLE_RULES: tuple[tuple[str, str], ...] = (
    ("해조", "seafood"),
    ("어패", "seafood"),
    ("수산", "seafood"),
    ("난류", "meat"),
    ("육류", "meat"),
    ("두류", "dairy_egg"),
    ("우유", "dairy_egg"),
    ("유제품", "dairy_egg"),
    ("곡류", "grain"),
    ("감자", "grain"),
    ("전분", "grain"),
    ("채소", "veg"),
    ("버섯", "veg"),
    ("과일", "veg"),
    ("과실", "veg"),
    ("조미료", "sauce"),
    ("유지", "sauce"),
    ("당류", "sauce"),
)
PANTRY_GROUP_WORDS = ("조미료", "유지", "당류")


@dataclass
class FoodRow:
    mfds_code: str
    name_ko: str
    food_group: str | None
    aisle_code: str
    is_pantry: bool
    kcal_100g: float | None
    protein_100g: float | None
    carb_100g: float | None
    fat_100g: float | None
    sugar_100g: float | None
    sodium_mg_100g: float | None
    allergens: set[str]
    base_date: str | None


def _norm(header: str) -> str:
    return re.sub(r"\s+", "", header.strip().lstrip("﻿"))


def resolve_columns(headers: list[str]) -> tuple[dict[str, str], list[str]]:
    """필드 → 실제 열 이름. 못 찾은 필수 필드 목록도 돌려줘요."""
    by_norm = {_norm(h): h for h in headers}
    found: dict[str, str] = {}
    for field_name, candidates in COLUMN_CANDIDATES.items():
        for cand in candidates:
            if _norm(cand) in by_norm:
                found[field_name] = by_norm[_norm(cand)]
                break
    missing = [f for f in REQUIRED if f not in found]
    return found, missing


def parse_number(raw: str | None) -> float | None:
    """빈 값과 '-'는 None(NULL), 'Tr'(미량)은 0으로 읽어요."""
    if raw is None:
        return None
    value = raw.strip().replace(",", "")
    if value in ("", "-", "—"):
        return None
    if value.lower() in ("tr", "trace"):
        return 0.0
    try:
        return float(value)
    except ValueError:
        return None


def basis_factor(raw: str | None) -> float:
    """'100g', '100mL' 같은 기준량을 100g당으로 맞추는 배수. 모르면 1."""
    if not raw:
        return 1.0
    m = re.search(r"(\d+(?:\.\d+)?)", raw)
    if not m:
        return 1.0
    amount = float(m.group(1))
    return 100.0 / amount if amount > 0 else 1.0


def aisle_for(group: str | None) -> str:
    if group:
        for word, code in AISLE_RULES:
            if word in group:
                return code
    return "etc"


def open_csv(path: Path) -> Iterator[dict[str, str]]:
    """공공데이터 CSV는 UTF-8 또는 CP949라서 둘 다 시도해요."""
    for encoding in ("utf-8-sig", "cp949"):
        try:
            with path.open(encoding=encoding, newline="") as f:
                rows = list(csv.DictReader(f))
            return iter(rows)
        except UnicodeDecodeError:
            continue
    raise ValueError(f"{path}: UTF-8과 CP949 둘 다 읽을 수 없어요")


def read_headers(path: Path) -> list[str]:
    rows = open_csv(path)
    first = next(rows, None)
    return list(first.keys()) if first else []


def iter_food_rows(path: Path) -> Iterator[FoodRow]:
    rows = list(open_csv(path))
    if not rows:
        return
    cols, missing = resolve_columns(list(rows[0].keys()))
    if missing:
        raise ValueError(
            f"필수 열을 못 찾았어요: {missing}. --show-columns로 열 이름을 확인하세요."
        )

    def get(row: dict[str, str], key: str) -> str | None:
        return row.get(cols[key]) if key in cols else None

    for row in rows:
        code = (get(row, "mfds_code") or "").strip()
        name = (get(row, "name_ko") or "").strip()
        if not code or not name:
            continue
        factor = basis_factor(get(row, "basis"))

        def per100(key: str, _row: dict[str, str] = row, _factor: float = factor) -> float | None:
            v = parse_number(get(_row, key))
            return None if v is None else round(v * _factor, 3)

        group = (get(row, "group") or "").strip() or None
        yield FoodRow(
            mfds_code=code,
            name_ko=name,
            food_group=group,
            aisle_code=aisle_for(group),
            is_pantry=bool(group and any(w in group for w in PANTRY_GROUP_WORDS)),
            kcal_100g=per100("kcal"),
            protein_100g=per100("protein"),
            carb_100g=per100("carb"),
            fat_100g=per100("fat"),
            sugar_100g=per100("sugar"),
            sodium_mg_100g=per100("sodium"),
            allergens=guess_allergens(name, group),
            base_date=(get(row, "base_date") or "").strip() or None,
        )
