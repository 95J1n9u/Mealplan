"""가져오기 스크립트가 쓰는 DB 작업. 스크립트(backend/scripts/)는 이 함수들을 부르기만 해요."""

import csv
import json
import re
from collections import defaultdict
from collections.abc import Iterable
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from sqlalchemy import delete, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.allergens import ALLERGENS, guess_allergens
from app.ingest import recipe_parser as rp
from app.ingest.foods_csv import FoodRow, aisle_for
from app.ingest.review import DishReviewInput, check_dish
from app.models import (
    Dish,
    DishIngredient,
    Food,
    FoodAllergen,
    FoodUnit,
    PurchaseUnit,
    RecipeStep,
)
from app.nutrition import FoodPer100, NutritionTotals, kcal_diff_pct, sum_ingredients

BATCH = 500
# 유사도로 맞춘 재료 표시. 검수 시트에서 확인한 뒤 이 줄을 지우면 돼요.
SIMILAR_PREFIX = "[유사도 확인]"


# ── 재료 (foods) ──────────────────────────────────────────────────────


async def upsert_foods(session: AsyncSession, rows: Iterable[FoodRow], source_version: str) -> int:
    """식약처 재료를 mfds_code 기준으로 넣거나 고쳐요. 알레르기는 추가만 하고 지우지 않아요."""
    count = 0
    batch: list[FoodRow] = []
    for row in rows:
        batch.append(row)
        if len(batch) >= BATCH:
            count += await _upsert_food_batch(session, batch, source_version)
            batch = []
    if batch:
        count += await _upsert_food_batch(session, batch, source_version)
    return count


async def _upsert_food_batch(session: AsyncSession, rows: list[FoodRow], version: str) -> int:
    by_code = {r.mfds_code: r for r in rows}  # 같은 코드가 겹치면 마지막 줄
    values = [
        {
            "mfds_code": r.mfds_code,
            "name_ko": r.name_ko,
            "food_group": r.food_group,
            "aisle_code": r.aisle_code,
            "is_pantry": r.is_pantry,
            "kcal_100g": r.kcal_100g,
            "protein_100g": r.protein_100g,
            "carb_100g": r.carb_100g,
            "fat_100g": r.fat_100g,
            "sugar_100g": r.sugar_100g,
            "sodium_mg_100g": r.sodium_mg_100g,
            "source": "mfds",
            "source_version": r.base_date or version,
        }
        for r in by_code.values()
    ]
    stmt = insert(Food).values(values)
    # 속성 이름(food_group)과 DB 열 이름(group)이 다를 수 있어서 열 이름으로 바꿔요.
    columns = [
        Food.__mapper__.columns[k].name for k in values[0] if k not in ("mfds_code", "source")
    ]
    stmt = stmt.on_conflict_do_update(
        index_elements=[Food.mfds_code],
        set_={c: stmt.excluded[c] for c in columns},
    ).returning(Food.id, Food.mfds_code)
    result = await session.execute(stmt)
    allergen_rows = [
        {"food_id": food_id, "allergen_code": code}
        for food_id, mfds_code in result.all()
        for code in by_code[mfds_code].allergens
    ]
    if allergen_rows:
        await session.execute(insert(FoodAllergen).values(allergen_rows).on_conflict_do_nothing())
    return len(values)


# ── 자체 보정 자료 (data/*.csv) ───────────────────────────────────────


@dataclass
class ReferenceReport:
    own_foods: int = 0
    food_units: int = 0
    purchase_units: int = 0
    food_allergens: int = 0
    unknown_names: list[str] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)


def _read_csv(path: Path) -> list[dict[str, str]]:
    if not path.exists():
        return []
    with path.open(encoding="utf-8-sig", newline="") as f:
        return [
            {k.strip(): (v or "").strip() for k, v in row.items() if k} for row in csv.DictReader(f)
        ]


def _num(value: str | None) -> float | None:
    return float(value) if value not in (None, "") else None


async def _food_ids_by_name(session: AsyncSession) -> dict[str, int]:
    rows = (await session.execute(select(Food.name_ko, Food.id).order_by(Food.id))).all()
    ids: dict[str, int] = {}
    for name, food_id in rows:
        ids.setdefault(name, food_id)
    return ids


async def import_reference(session: AsyncSession, data_dir: Path) -> ReferenceReport:
    """own_foods, food_units, purchase_units, food_allergens CSV를 넣어요 (이름은 foods.name_ko)."""
    report = ReferenceReport()

    # 1) 자체 보정 재료: 데이터에 없거나 이름이 다른 재료 (source = own, 출처 메모 필수)
    names = await _food_ids_by_name(session)
    for row in _read_csv(data_dir / "own_foods.csv"):
        name = row.get("name_ko", "")
        if not name:
            continue
        if not row.get("source_note"):
            report.errors.append(f"own_foods.csv '{name}': source_note(출처 메모)가 비어 있어요")
            continue
        values: dict[str, Any] = {
            "name_ko": name,
            "food_group": row.get("group") or None,
            "aisle_code": row.get("aisle_code") or aisle_for(row.get("group")),
            "is_pantry": row.get("is_pantry", "").lower() in ("1", "true", "y", "yes"),
            "kcal_100g": _num(row.get("kcal_100g")),
            "protein_100g": _num(row.get("protein_100g")),
            "carb_100g": _num(row.get("carb_100g")),
            "fat_100g": _num(row.get("fat_100g")),
            "sugar_100g": _num(row.get("sugar_100g")),
            "sodium_mg_100g": _num(row.get("sodium_mg_100g")),
            "source": "own",
            "source_note": row["source_note"],
        }
        existing_id = names.get(name)
        if existing_id is not None:
            food = await session.get(Food, existing_id)
            assert food is not None
            if food.source != "own":
                report.errors.append(f"own_foods.csv '{name}': 식약처 재료와 이름이 같아요")
                continue
            for k, v in values.items():
                setattr(food, k, v)
        else:
            food = Food(**values)
            session.add(food)
            await session.flush()
            names[name] = food.id
        for code in guess_allergens(name, values["food_group"]):
            await session.execute(
                insert(FoodAllergen)
                .values(food_id=food.id, allergen_code=code)
                .on_conflict_do_nothing()
            )
        report.own_foods += 1

    def food_id_for(row: dict[str, str], file: str) -> int | None:
        food_id = names.get(row.get("name_ko", ""))
        if food_id is None:
            report.unknown_names.append(f"{file}: {row.get('name_ko')}")
        return food_id

    # 2) 단위 환산표
    for row in _read_csv(data_dir / "food_units.csv"):
        food_id = food_id_for(row, "food_units.csv")
        grams = _num(row.get("grams"))
        if food_id is None or grams is None:
            continue
        stmt = insert(FoodUnit).values(food_id=food_id, unit=row["unit"], grams=grams)
        await session.execute(
            stmt.on_conflict_do_update(
                index_elements=[FoodUnit.food_id, FoodUnit.unit], set_={"grams": grams}
            )
        )
        report.food_units += 1

    # 3) 구매 단위: 파일에 나온 재료는 통째로 바꿔요
    purchase_rows = _read_csv(data_dir / "purchase_units.csv")
    replaced: set[int] = set()
    for row in purchase_rows:
        food_id = food_id_for(row, "purchase_units.csv")
        grams = _num(row.get("grams"))
        if food_id is None or grams is None:
            continue
        if food_id not in replaced:
            await session.execute(delete(PurchaseUnit).where(PurchaseUnit.food_id == food_id))
            replaced.add(food_id)
        session.add(
            PurchaseUnit(
                food_id=food_id, label=row["label"], grams=grams, sort=int(row.get("sort") or 0)
            )
        )
        report.purchase_units += 1

    # 4) 직접 붙이는 알레르기 (아황산류처럼 이름으로 알 수 없는 것)
    for row in _read_csv(data_dir / "food_allergens.csv"):
        code = row.get("allergen_code", "")
        if code not in ALLERGENS:
            report.errors.append(f"food_allergens.csv: 모르는 알레르기 코드 '{code}'")
            continue
        food_id = food_id_for(row, "food_allergens.csv")
        if food_id is None:
            continue
        await session.execute(
            insert(FoodAllergen)
            .values(food_id=food_id, allergen_code=code)
            .on_conflict_do_nothing()
        )
        report.food_allergens += 1

    return report


# ── 레시피 (dishes) ───────────────────────────────────────────────────


def load_raw_recipes(path: Path) -> list[dict[str, str]]:
    """fetch_recipes.py가 저장한 원본 파일에서 레시피 행을 꺼내요."""
    data = json.loads(path.read_text(encoding="utf-8"))
    rows: list[dict[str, str]] = []
    for page in data["pages"]:
        rows.extend(page.get("COOKRCP01", {}).get("row", []) or [])
    return rows


async def _food_maps(
    session: AsyncSession,
) -> tuple[dict[int, str], dict[int, FoodPer100], dict[int, dict[str, float]]]:
    foods = (await session.execute(select(Food))).scalars().all()
    names = {f.id: f.name_ko for f in foods}
    per100 = {
        f.id: FoodPer100(f.id, f.kcal_100g, f.protein_100g, f.carb_100g, f.fat_100g) for f in foods
    }
    units: dict[int, dict[str, float]] = defaultdict(dict)
    for u in (await session.execute(select(FoodUnit))).scalars():
        units[u.food_id][u.unit] = u.grams
    return names, per100, units


@dataclass
class ParseReport:
    dishes: int = 0
    skipped_not_draft: int = 0
    ingredients: int = 0
    unmatched: list[dict[str, Any]] = field(default_factory=list)
    fuzzy: list[dict[str, Any]] = field(default_factory=list)


async def parse_recipes(
    session: AsyncSession,
    rows: list[dict[str, str]],
    aliases: dict[str, str],
    pinch: dict[str, float] | None = None,
    no_nutrition: set[str] | None = None,
) -> ParseReport:
    """레시피 행을 draft 메뉴로 넣어요. 이미 draft가 아닌 메뉴(검수됨·숨김)는 건드리지 않아요."""
    names, per100, units = await _food_maps(session)
    # 열량이 비어 있는 재료는 영양을 계산할 수 없어서 매칭 후보에서 빼요.
    usable = {fid: n for fid, n in names.items() if per100[fid].kcal is not None}
    matcher = rp.FoodMatcher(foods=usable, aliases=aliases, no_nutrition=no_nutrition or set())
    report = ParseReport()

    existing = {
        d.source_ref: d
        for d in (await session.execute(select(Dish).where(Dish.source == "mfds"))).scalars()
    }

    for row in rows:
        ref = str(row.get("RCP_SEQ", "")).strip()
        dish_name = (row.get("RCP_NM") or "").strip()
        if not ref or not dish_name:
            continue
        dish = existing.get(ref)
        if dish is not None and dish.status != "draft":
            report.skipped_not_draft += 1
            continue

        # 재료가 "2인분 기준"이면 g을 인분 수로 나눠 1인분으로 맞춰요.
        servings = rp.servings_in_parts(row.get("RCP_PARTS_DTLS"))
        ingredients, unmatched_parts = _match_parts(
            rp.split_parts(row.get("RCP_PARTS_DTLS")),
            servings,
            matcher,
            units,
            pinch or {},
            report,
            ref,
            dish_name,
        )

        totals = sum_ingredients((per100[fid], g) for fid, g, _, eat in ingredients if eat)
        ratio = (totals.protein_g * 4 / totals.kcal) if totals.kcal > 0 else None

        if dish is None:
            dish = Dish(source="mfds", source_ref=ref)
            session.add(dish)
        dish.name_ko = dish_name
        dish.slot_role = rp.slot_role_for(row.get("RCP_PAT2"), ratio)
        dish.cuisine = rp.guess_cuisine(dish_name)
        dish.serving_g = rp.number_or_none(row.get("INFO_WGT")) or (totals.grams or None)
        dish.kcal = totals.kcal if ingredients else None
        dish.protein_g = totals.protein_g if ingredients else None
        dish.carb_g = totals.carb_g if ingredients else None
        dish.fat_g = totals.fat_g if ingredients else None
        dish.ref_kcal = rp.number_or_none(row.get("INFO_ENG"))
        dish.ref_carb_g = rp.number_or_none(row.get("INFO_CAR"))
        dish.ref_protein_g = rp.number_or_none(row.get("INFO_PRO"))
        dish.ref_fat_g = rp.number_or_none(row.get("INFO_FAT"))
        dish.ref_sodium_mg = rp.number_or_none(row.get("INFO_NA"))
        dish.tags = rp.parse_tags(row.get("HASH_TAG"))
        dish.unmatched_parts = unmatched_parts
        dish.status = "draft"
        await session.flush()

        await session.execute(delete(DishIngredient).where(DishIngredient.dish_id == dish.id))
        await session.execute(delete(RecipeStep).where(RecipeStep.dish_id == dish.id))
        session.add_all(
            DishIngredient(
                dish_id=dish.id,
                food_id=fid,
                grams_per_serving=g,
                raw_text=raw[:200],
                in_nutrition=eat,
            )
            for fid, g, raw, eat in ingredients
        )
        session.add_all(
            RecipeStep(dish_id=dish.id, step_no=i, text=text)
            for i, text in enumerate(rp.recipe_steps(row), start=1)
        )
        report.dishes += 1
        report.ingredients += len(ingredients)
    await session.flush()
    return report


def _match_parts(
    parts: list[str],
    servings: int,
    matcher: "rp.FoodMatcher",
    units: dict[int, dict[str, float]],
    pinch: dict[str, float],
    report: ParseReport,
    ref: str,
    dish_name: str,
) -> tuple[list[tuple[int, float, str, bool]], list[str]]:
    """재료 줄을 foods와 맞추고 1인분 g으로 바꿔요. (맞춘 재료, 못 맞춘 줄)

    맞춘 재료는 (food_id, 1인분 g, 원래 줄, 영양 계산에 넣는지)예요.
    """
    ingredients: list[tuple[int, float, str, bool]] = []
    unmatched_parts: list[str] = []
    lines = [rp.parse_line(part) for part in parts]
    bare_g = rp.bare_numbers_are_grams(lines)
    for part, line in zip(parts, lines, strict=True):
        if bare_g and line.grams is None and line.qty is not None and line.unit is None:
            line.grams, line.note = line.qty, rp.BARE_G_NOTE
        match = matcher.match(line.name) if line.name else None
        grams, note = (
            rp.to_grams(line, units.get(match.food_id, {}), pinch.get(match.food_name))
            if match
            else (None, None)
        )
        if match is None or grams is None:
            unmatched_parts.append(part)
            report.unmatched.append(
                {
                    "rcp_seq": ref,
                    "dish_name": dish_name,
                    "raw": part,
                    "name": line.name,
                    "matched_food": match.food_name if match else "",
                    "reason": "재료 못 찾음" if match is None else (note or "그램 모름"),
                }
            )
            continue
        if match.method == "similar":
            # 이름이 비슷하다는 이유로만 맞춘 재료는 사람이 확인하기 전까지 reviewed를 막아요.
            unmatched_parts.append(f"{SIMILAR_PREFIX} {part} → {match.food_name}")
            report.fuzzy.append(
                {"rcp_seq": ref, "name": line.name, "matched_food": match.food_name}
            )
        ingredients.append((match.food_id, round(grams / servings, 1), part, match.in_nutrition))
    return ingredients, unmatched_parts


# 농식품부 레시피: 나라 이름 → cuisine, 유형 → slot_role
MAFRA_CUISINE = {"한식": "korean", "서양": "western", "이탈리아": "western", "중국": "chinese",
                 "일본": "japanese"}  # fmt: skip
MAFRA_SLOT = {
    "밥": "staple", "국": "soup", "찌개/전골/스튜": "soup", "만두/면류": "one_dish",
    "나물/생채/샐러드": "side", "밑반찬/김치": "side", "양식": "one_dish",
    "그라탕/리조또": "one_dish", "피자": "one_dish", "샌드위치/햄버거": "one_dish",
    "도시락/간식": "snack", "떡/한과": "snack", "빵/과자": "snack", "음료": "snack",
}  # fmt: skip
MAFRA_PROTEIN_SIDES = {"볶음", "구이", "찜", "조림", "부침", "튀김/커틀릿"}


def mafra_slot_role(ty_nm: str | None, protein_kcal_ratio: float | None) -> str | None:
    """유형으로 역할을 정해요. 볶음·구이 같은 반찬은 단백질 열량 비율 25% 이상이면 main."""
    ty = (ty_nm or "").strip()
    if ty in MAFRA_PROTEIN_SIDES:
        return "main" if (protein_kcal_ratio or 0) >= 0.25 else "side"
    return MAFRA_SLOT.get(ty)


async def parse_mafra_recipes(
    session: AsyncSession,
    data: dict[str, list[dict[str, Any]]],
    aliases: dict[str, str],
    pinch: dict[str, float] | None = None,
    no_nutrition: set[str] | None = None,
) -> ParseReport:
    """농식품부 레시피(기본정보·재료정보)를 source=mafra draft 메뉴로 넣어요.

    재료 g은 분량(QNT, "2인분")으로 나눠 1인분으로 맞추고, 열량(CALORIE)은 참고값으로만 둬요.
    이미 draft가 아닌 메뉴(검수됨·숨김)는 건드리지 않아요.
    """
    names, per100, units = await _food_maps(session)
    usable = {fid: n for fid, n in names.items() if per100[fid].kcal is not None}
    matcher = rp.FoodMatcher(foods=usable, aliases=aliases, no_nutrition=no_nutrition or set())
    report = ParseReport()
    existing = {
        d.source_ref: d
        for d in (await session.execute(select(Dish).where(Dish.source == "mafra"))).scalars()
    }
    parts_by_recipe: dict[str, list[tuple[int, str]]] = defaultdict(list)
    for r in data.get("ingredients", []):
        text = f"{r.get('IRDNT_NM') or ''} {r.get('IRDNT_CPCTY') or ''}".strip()
        parts_by_recipe[str(r.get("RECIPE_ID"))].append((int(r.get("IRDNT_SN") or 0), text))

    for row in data.get("basic", []):
        ref = str(row.get("RECIPE_ID", "")).strip()
        dish_name = (row.get("RECIPE_NM_KO") or "").strip()
        if not ref or not dish_name:
            continue
        dish = existing.get(ref)
        if dish is not None and dish.status != "draft":
            report.skipped_not_draft += 1
            continue
        parts = [t for _, t in sorted(parts_by_recipe.get(ref, []))]
        servings = rp.servings_in_parts(row.get("QNT"))
        ingredients, unmatched_parts = _match_parts(
            parts, servings, matcher, units, pinch or {}, report, f"mafra:{ref}", dish_name
        )
        totals = sum_ingredients((per100[fid], g) for fid, g, _, eat in ingredients if eat)
        ratio = (totals.protein_g * 4 / totals.kcal) if totals.kcal > 0 else None

        if dish is None:
            dish = Dish(source="mafra", source_ref=ref)
            session.add(dish)
        dish.name_ko = dish_name
        dish.slot_role = mafra_slot_role(row.get("TY_NM"), ratio)
        dish.cuisine = MAFRA_CUISINE.get((row.get("NATION_NM") or "").strip(), "other")
        dish.serving_g = totals.grams or None
        dish.kcal = totals.kcal if ingredients else None
        dish.protein_g = totals.protein_g if ingredients else None
        dish.carb_g = totals.carb_g if ingredients else None
        dish.fat_g = totals.fat_g if ingredients else None
        dish.ref_kcal = rp.number_or_none(re.sub(r"[^\d.]", "", row.get("CALORIE") or ""))
        dish.prep_minutes = (
            int(m.group()) if (m := re.search(r"\d+", row.get("COOKING_TIME") or "")) else None
        )
        dish.tags = [t for t in (row.get("TY_NM"), row.get("NATION_NM")) if t]
        dish.unmatched_parts = unmatched_parts
        dish.status = "draft"
        await session.flush()

        await session.execute(delete(DishIngredient).where(DishIngredient.dish_id == dish.id))
        session.add_all(
            DishIngredient(
                dish_id=dish.id,
                food_id=fid,
                grams_per_serving=g,
                raw_text=raw[:200],
                in_nutrition=eat,
            )
            for fid, g, raw, eat in ingredients
        )
        report.dishes += 1
        report.ingredients += len(ingredients)
    await session.flush()
    return report


# ── 검수 시트 ─────────────────────────────────────────────────────────

DISH_COLUMNS = [
    "dish_id", "name_ko", "status", "slot_role", "cuisine", "serving_g", "portion_min",
    "portion_max", "prep_minutes", "tags", "review_note",
    # 아래는 읽기 전용 (고쳐도 반영 안 됨)
    "kcal_calc", "kcal_ref", "kcal_diff_pct", "protein_g", "carb_g", "fat_g", "allergens",
    "ingredient_count", "unmatched_count", "source_ref", "problems",
]  # fmt: skip
INGREDIENT_COLUMNS = [
    "dish_id", "dish_name", "food_id", "food_name", "grams_per_serving", "optional",
    "in_nutrition", "raw_text",
]  # fmt: skip


async def _allergens_by_dish(session: AsyncSession) -> dict[int, set[str]]:
    rows = await session.execute(
        select(DishIngredient.dish_id, FoodAllergen.allergen_code).join(
            FoodAllergen, FoodAllergen.food_id == DishIngredient.food_id
        )
    )
    result: dict[int, set[str]] = defaultdict(set)
    for dish_id, code in rows:
        result[dish_id].add(code)
    return result


async def export_review(
    session: AsyncSession, out_dir: Path, statuses: list[str], stamp: str
) -> tuple[Path, Path, int]:
    """검수 시트 두 개(메뉴, 재료)를 만들어요. 엑셀에서 바로 열리게 UTF-8 BOM으로 써요."""
    names, per100, _ = await _food_maps(session)
    dishes = (
        (await session.execute(select(Dish).where(Dish.status.in_(statuses)).order_by(Dish.id)))
        .scalars()
        .all()
    )
    dish_ids = [d.id for d in dishes]
    ingredients = (
        (
            await session.execute(
                select(DishIngredient)
                .where(DishIngredient.dish_id.in_(dish_ids))
                .order_by(DishIngredient.dish_id, DishIngredient.id)
            )
        )
        .scalars()
        .all()
    )
    by_dish: dict[int, list[DishIngredient]] = defaultdict(list)
    for ing in ingredients:
        by_dish[ing.dish_id].append(ing)
    allergens = await _allergens_by_dish(session)

    out_dir.mkdir(parents=True, exist_ok=True)
    dish_path = out_dir / f"dishes_{stamp}.csv"
    ing_path = out_dir / f"dish_ingredients_{stamp}.csv"
    with dish_path.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=DISH_COLUMNS)
        w.writeheader()
        for d in dishes:
            ings = by_dish[d.id]
            totals = _nutrition_of(per100, ings)
            problems = check_dish(_review_input(d, len(ings), len(totals.missing_food_ids)))
            w.writerow(
                {
                    "dish_id": d.id,
                    "name_ko": d.name_ko,
                    "status": d.status,
                    "slot_role": d.slot_role or "",
                    "cuisine": d.cuisine,
                    "serving_g": _fmt(d.serving_g),
                    "portion_min": _fmt(d.portion_min),
                    "portion_max": _fmt(d.portion_max),
                    "prep_minutes": d.prep_minutes or "",
                    "tags": ",".join(d.tags or []),
                    "review_note": d.review_note or "",
                    "kcal_calc": _fmt(d.kcal),
                    "kcal_ref": _fmt(d.ref_kcal),
                    "kcal_diff_pct": _fmt(kcal_diff_pct(d.kcal, d.ref_kcal)),
                    "protein_g": _fmt(d.protein_g),
                    "carb_g": _fmt(d.carb_g),
                    "fat_g": _fmt(d.fat_g),
                    "allergens": ",".join(sorted(allergens.get(d.id, set()))),
                    "ingredient_count": len(ings),
                    "unmatched_count": len(d.unmatched_parts or []),
                    "source_ref": d.source_ref or "",
                    "problems": "; ".join(problems),
                }
            )
    with ing_path.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=INGREDIENT_COLUMNS)
        w.writeheader()
        for d in dishes:
            for i in by_dish[d.id]:
                w.writerow(
                    {
                        "dish_id": d.id,
                        "dish_name": d.name_ko,
                        "food_id": i.food_id,
                        "food_name": names.get(i.food_id, ""),
                        "grams_per_serving": _fmt(i.grams_per_serving),
                        "optional": "1" if i.optional else "",
                        "in_nutrition": "1" if i.in_nutrition else "0",
                        "raw_text": i.raw_text or "",
                    }
                )
            # 못 맞춘 줄은 food_id를 비워서 내보내요. 채우거나, 필요 없으면 줄을 지우세요.
            for part in d.unmatched_parts or []:
                w.writerow({"dish_id": d.id, "dish_name": d.name_ko, "raw_text": part})
    return dish_path, ing_path, len(dishes)


def _fmt(v: float | None) -> str:
    if v is None:
        return ""
    return f"{v:g}"


def _review_input(d: Dish, ingredient_count: int, missing: int) -> DishReviewInput:
    return DishReviewInput(
        slot_role=d.slot_role,
        serving_g=d.serving_g,
        portion_min=d.portion_min,
        portion_max=d.portion_max,
        kcal=d.kcal,
        ref_kcal=d.ref_kcal,
        review_note=d.review_note,
        ingredient_count=ingredient_count,
        unmatched_parts=list(d.unmatched_parts or []),
        missing_nutrient_foods=missing,
    )


@dataclass
class ApplyReport:
    updated: int = 0
    reviewed: int = 0
    kept_draft: list[tuple[int, str, list[str]]] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)


async def apply_review(
    session: AsyncSession, dish_csv: Path, ingredient_csv: Path | None
) -> ApplyReport:
    """고친 검수 시트를 반영해요. reviewed는 검수 기준을 모두 넘을 때만 돼요.

    메뉴는 dish_id로 찾아요. 다만 시트의 source_ref가 그 메뉴와 다르면(다른 DB에서 만든 시트)
    source_ref로 찾아요. 직접 작성 메뉴처럼 DB마다 id가 다른 메뉴도 같은 시트로 반영할 수 있어요.
    """
    report = ApplyReport()
    names, per100, _ = await _food_maps(session)
    id_by_name = {}
    for fid in sorted(names):
        id_by_name.setdefault(names[fid], fid)

    ing_rows: dict[int, list[dict[str, str]]] = defaultdict(list)
    if ingredient_csv is not None:
        for row in _read_csv(ingredient_csv):
            if row.get("dish_id"):
                ing_rows[int(row["dish_id"])].append(row)

    for row in _read_csv(dish_csv):
        try:
            dish_id = int(row["dish_id"])
        except (KeyError, ValueError):
            report.errors.append(f"dish_id가 잘못된 줄: {row}")
            continue
        sheet_id = dish_id
        dish = await session.get(Dish, dish_id)
        ref = (row.get("source_ref") or "").strip()
        if ref and (dish is None or dish.source_ref != ref):
            dish = (
                (await session.execute(select(Dish).where(Dish.source_ref == ref)))
                .scalars()
                .first()
            )
        if dish is None:
            report.errors.append(f"dish_id {dish_id}: 없는 메뉴")
            continue
        dish_id = dish.id
        try:
            dish.slot_role = row.get("slot_role") or None
            dish.cuisine = row.get("cuisine") or "korean"
            dish.serving_g = _num(row.get("serving_g"))
            dish.portion_min = _num(row.get("portion_min"))
            dish.portion_max = _num(row.get("portion_max"))
            dish.prep_minutes = int(row["prep_minutes"]) if row.get("prep_minutes") else None
            dish.tags = [t.strip() for t in (row.get("tags") or "").split(",") if t.strip()]
            dish.review_note = row.get("review_note") or None
        except ValueError as e:
            report.errors.append(f"dish_id {dish_id}: 숫자 칸 오류 ({e})")
            continue

        if sheet_id in ing_rows:
            await session.execute(delete(DishIngredient).where(DishIngredient.dish_id == dish_id))
            unmatched: list[str] = []
            for ir in ing_rows[sheet_id]:
                fid = _resolve_food(ir, names, id_by_name)
                grams = _num(ir.get("grams_per_serving"))
                if fid is None or grams is None or grams <= 0:
                    unmatched.append(ir.get("raw_text") or ir.get("food_name") or "?")
                    continue
                session.add(
                    DishIngredient(
                        dish_id=dish_id,
                        food_id=fid,
                        grams_per_serving=grams,
                        optional=ir.get("optional", "") in ("1", "true", "y"),
                        in_nutrition=_in_nutrition(ir.get("in_nutrition")),
                        raw_text=(ir.get("raw_text") or None),
                    )
                )
            dish.unmatched_parts = unmatched
            await session.flush()

        ings = (
            (await session.execute(select(DishIngredient).where(DishIngredient.dish_id == dish_id)))
            .scalars()
            .all()
        )
        totals = _nutrition_of(per100, ings)
        dish.kcal = totals.kcal if ings else None
        dish.protein_g = totals.protein_g if ings else None
        dish.carb_g = totals.carb_g if ings else None
        dish.fat_g = totals.fat_g if ings else None
        if dish.serving_g is None and ings:
            dish.serving_g = totals.grams

        wanted = row.get("status") or dish.status
        if wanted == "reviewed":
            problems = check_dish(_review_input(dish, len(ings), len(totals.missing_food_ids)))
            if problems:
                dish.status = "draft"
                report.kept_draft.append((dish_id, dish.name_ko, problems))
            else:
                dish.status = "reviewed"
                report.reviewed += 1
        elif wanted in ("draft", "hidden"):
            dish.status = wanted
        else:
            report.errors.append(f"dish_id {dish_id}: 모르는 status '{wanted}'")
        report.updated += 1
    await session.flush()
    return report


def _nutrition_of(per100: dict[int, FoodPer100], ings) -> NutritionTotals:
    """메뉴 재료 중 영양 계산에 넣는 것(in_nutrition)만 더해요."""
    return sum_ingredients(
        (per100[i.food_id], i.grams_per_serving) for i in ings if i.in_nutrition is not False
    )


def _in_nutrition(value: str | None) -> bool:
    """검수 시트의 in_nutrition 칸. 비어 있으면 넣는 것으로 봐요."""
    return (value or "").strip().lower() not in ("0", "false", "n", "no", "제외")


def _resolve_food(row: dict[str, str], names: dict[int, str], id_by_name: dict[str, int]):
    if row.get("food_id"):
        try:
            fid = int(row["food_id"])
        except ValueError:
            return None
        return fid if fid in names else None
    if row.get("food_name"):
        return id_by_name.get(row["food_name"])
    return None


async def m1_status(session: AsyncSession) -> dict[str, int]:
    """M1 완료 기준 확인: 검수된 메뉴 수와 그중 kcal이 식약처 값 ±25% 안인 수."""
    dishes = (await session.execute(select(Dish).where(Dish.status == "reviewed"))).scalars().all()
    within = sum(
        1
        for d in dishes
        if (diff := kcal_diff_pct(d.kcal, d.ref_kcal)) is not None and abs(diff) <= 25
    )
    total_foods = len((await session.execute(select(Food.id))).all())
    return {"foods": total_foods, "reviewed": len(dishes), "reviewed_within_25pct": within}


# ── 직접 작성한 메뉴 (data/own_dishes.csv) ──────────────────────────────


@dataclass
class OwnDishReport:
    created: int = 0
    updated: int = 0
    skipped_not_draft: int = 0
    unknown: list[str] = field(default_factory=list)


async def import_own_dishes(
    session: AsyncSession, dishes: list[dict[str, str]], ingredients: list[dict[str, str]]
) -> OwnDishReport:
    """직접 작성한 메뉴(source=own)를 draft로 넣어요. 영양은 재료 g × foods로만 계산해요.

    - dishes: key, name_ko, cuisine, slot_role, prep_minutes, tags, note
    - ingredients: key, food_name(foods.name_ko와 글자까지 같음), grams(1인분), optional
    검수가 끝난 메뉴(reviewed·hidden)는 덮어쓰지 않아요.
    식약처 참고 열량이 없어서 사람 검수가 꼭 필요해요.
    """
    names, per100, _ = await _food_maps(session)
    id_by_name: dict[str, int] = {}
    for fid in sorted(names):
        id_by_name.setdefault(names[fid], fid)
    by_key: dict[str, list[dict[str, str]]] = defaultdict(list)
    for row in ingredients:
        if row.get("key"):
            by_key[row["key"]].append(row)
    existing = {
        d.source_ref: d
        for d in (await session.execute(select(Dish).where(Dish.source == "own"))).scalars()
    }
    report = OwnDishReport()
    for row in dishes:
        key, name = row.get("key", ""), row.get("name_ko", "")
        if not key or not name:
            continue
        dish = existing.get(key)
        if dish is not None and dish.status != "draft":
            report.skipped_not_draft += 1
            continue
        if dish is None:
            dish = Dish(source="own", source_ref=key)
            session.add(dish)
            report.created += 1
        else:
            report.updated += 1

        ings: list[tuple[int, float, bool, str]] = []
        unmatched: list[str] = []
        for ir in by_key.get(key, []):
            food_name = ir.get("food_name", "")
            fid = id_by_name.get(food_name)
            grams = _num(ir.get("grams"))
            if fid is None or grams is None or grams <= 0:
                unmatched.append(f"{food_name} {ir.get('grams', '')}".strip())
                report.unknown.append(f"{key}: {food_name}")
                continue
            optional = ir.get("optional", "") in ("1", "true", "y")
            ings.append((fid, grams, optional, f"{food_name} {grams:g}g"))
        totals = sum_ingredients((per100[fid], g) for fid, g, _, _ in ings)

        dish.name_ko = name
        dish.cuisine = row.get("cuisine") or rp.guess_cuisine(name)
        dish.slot_role = row.get("slot_role") or None
        dish.prep_minutes = int(row["prep_minutes"]) if row.get("prep_minutes") else None
        dish.tags = [t.strip() for t in (row.get("tags") or "").split("|") if t.strip()]
        dish.review_note = row.get("note") or None
        dish.serving_g = totals.grams or None
        dish.kcal = totals.kcal if ings else None
        dish.protein_g = totals.protein_g if ings else None
        dish.carb_g = totals.carb_g if ings else None
        dish.fat_g = totals.fat_g if ings else None
        dish.unmatched_parts = unmatched
        dish.status = "draft"
        await session.flush()

        await session.execute(delete(DishIngredient).where(DishIngredient.dish_id == dish.id))
        session.add_all(
            DishIngredient(
                dish_id=dish.id, food_id=fid, grams_per_serving=g, optional=opt, raw_text=raw
            )
            for fid, g, opt, raw in ings
        )
    await session.flush()
    return report
