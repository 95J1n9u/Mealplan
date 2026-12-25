"""재료·메뉴 공용 데이터 (명세서: 데이터 모델 > 재료·메뉴).

영양 숫자의 기준은 언제나 foods(100g당)예요. dishes의 kcal 등은 dish_ingredients × foods로
계산해 저장한 값이고, ref_* 는 식약처 레시피 DB 값으로 비교용 참고값이에요.
"""

from datetime import datetime

from sqlalchemy import (
    ARRAY,
    Boolean,
    CheckConstraint,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    SmallInteger,
    String,
    Text,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base, in_values

FOOD_SOURCES = ("mfds", "own")
SLOT_ROLES = ("staple", "main", "side", "soup", "one_dish", "snack")
# 메뉴 분류: 한식·양식·중식·일식, 나머지(동남아·멕시칸·퓨전 등)는 other
CUISINES = ("korean", "western", "chinese", "japanese", "other")
# 메뉴 출처: mfds(식약처 COOKRCP01), mafra(농식품부 레시피), own(직접 작성·검수)
DISH_SOURCES = ("mfds", "mafra", "own")
DISH_STATUSES = ("draft", "reviewed", "hidden")
FOOD_UNITS = ("개", "큰술", "작은술", "컵", "줌", "g")


class Aisle(Base):
    """장보기 매대 묶음."""

    __tablename__ = "aisles"

    code: Mapped[str] = mapped_column(String(16), primary_key=True)
    name_ko: Mapped[str] = mapped_column(String(32))
    sort: Mapped[int] = mapped_column(SmallInteger)


class Food(Base):
    """재료 100g당 영양. 빈 값은 0이 아니라 NULL."""

    __tablename__ = "foods"
    __table_args__ = (CheckConstraint(in_values("source", FOOD_SOURCES), name="source"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    mfds_code: Mapped[str | None] = mapped_column(String(32), unique=True)
    name_ko: Mapped[str] = mapped_column(String(200), index=True)
    food_group: Mapped[str | None] = mapped_column("group", String(100))
    aisle_code: Mapped[str] = mapped_column(ForeignKey("aisles.code"), server_default="etc")
    is_pantry: Mapped[bool] = mapped_column(Boolean, server_default="false")
    kcal_100g: Mapped[float | None] = mapped_column(Float)
    protein_100g: Mapped[float | None] = mapped_column(Float)
    carb_100g: Mapped[float | None] = mapped_column(Float)
    fat_100g: Mapped[float | None] = mapped_column(Float)
    sugar_100g: Mapped[float | None] = mapped_column(Float)
    sodium_mg_100g: Mapped[float | None] = mapped_column(Float)
    source: Mapped[str] = mapped_column(String(8), server_default="mfds")
    source_version: Mapped[str | None] = mapped_column(String(64))
    # source = own일 때 출처 메모 (명세서: 자체 보정)
    source_note: Mapped[str | None] = mapped_column(Text)


class FoodUnit(Base):
    """ "계란 1개 = 50g" 같은 환산표."""

    __tablename__ = "food_units"
    __table_args__ = (
        UniqueConstraint("food_id", "unit"),
        CheckConstraint(in_values("unit", FOOD_UNITS), name="unit"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    food_id: Mapped[int] = mapped_column(ForeignKey("foods.id", ondelete="CASCADE"))
    unit: Mapped[str] = mapped_column(String(8))
    grams: Mapped[float] = mapped_column(Float)


class PurchaseUnit(Base):
    """장보기 구매 단위 ("15구 1판" = 900g)."""

    __tablename__ = "purchase_units"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    food_id: Mapped[int] = mapped_column(ForeignKey("foods.id", ondelete="CASCADE"), index=True)
    label: Mapped[str] = mapped_column(String(64))
    grams: Mapped[float] = mapped_column(Float)
    sort: Mapped[int] = mapped_column(SmallInteger, server_default="0")


class FoodAllergen(Base):
    """알레르기 거르기 기준."""

    __tablename__ = "food_allergens"

    food_id: Mapped[int] = mapped_column(
        ForeignKey("foods.id", ondelete="CASCADE"), primary_key=True
    )
    allergen_code: Mapped[str] = mapped_column(String(32), primary_key=True)


class Dish(Base):
    """메뉴. 검수가 끝난 reviewed만 식단에 나와요."""

    __tablename__ = "dishes"
    __table_args__ = (
        UniqueConstraint("source", "source_ref"),
        CheckConstraint(f"slot_role IS NULL OR {in_values('slot_role', SLOT_ROLES)}", "slot_role"),
        CheckConstraint(in_values("cuisine", CUISINES), name="cuisine"),
        CheckConstraint(in_values("status", DISH_STATUSES), name="status"),
        CheckConstraint(in_values("source", DISH_SOURCES), name="source"),
        Index("ix_dishes_status_slot_role", "status", "slot_role"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    name_ko: Mapped[str] = mapped_column(String(200))
    # draft에서는 비어 있을 수 있고, reviewed가 되려면 반드시 채워야 해요.
    slot_role: Mapped[str | None] = mapped_column(String(16))
    cuisine: Mapped[str] = mapped_column(String(16), server_default="korean")
    serving_g: Mapped[float | None] = mapped_column(Float)
    # 1인분 기준 계산값 (dish_ingredients × foods)
    kcal: Mapped[float | None] = mapped_column(Float)
    protein_g: Mapped[float | None] = mapped_column(Float)
    carb_g: Mapped[float | None] = mapped_column(Float)
    fat_g: Mapped[float | None] = mapped_column(Float)
    # 식약처 레시피 DB 값: 비교용 참고값, 앱에 보여주지 않음
    ref_kcal: Mapped[float | None] = mapped_column(Float)
    ref_protein_g: Mapped[float | None] = mapped_column(Float)
    ref_carb_g: Mapped[float | None] = mapped_column(Float)
    ref_fat_g: Mapped[float | None] = mapped_column(Float)
    ref_sodium_mg: Mapped[float | None] = mapped_column(Float)
    portion_min: Mapped[float | None] = mapped_column(Float)
    portion_max: Mapped[float | None] = mapped_column(Float)
    tags: Mapped[list[str]] = mapped_column(ARRAY(String), server_default=text("'{}'"))
    prep_minutes: Mapped[int | None] = mapped_column(SmallInteger)
    status: Mapped[str] = mapped_column(String(16), server_default="draft")
    source: Mapped[str] = mapped_column(String(8), server_default="mfds")
    source_ref: Mapped[str | None] = mapped_column(String(64))
    # 명세서 필드. 레시피 사진은 쓰지 않기로 해서 비워 둬요 (CLAUDE.md 규칙 7).
    image_url: Mapped[str | None] = mapped_column(String(500))
    review_note: Mapped[str | None] = mapped_column(Text)
    # foods와 못 맞춘 재료 줄. 비어 있어야 reviewed가 될 수 있어요 (검수 기준: 재료가 모두 연결됨).
    unmatched_parts: Mapped[list[str]] = mapped_column(ARRAY(String), server_default=text("'{}'"))
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class DishIngredient(Base):
    """1인분 기준 g."""

    __tablename__ = "dish_ingredients"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    dish_id: Mapped[int] = mapped_column(ForeignKey("dishes.id", ondelete="CASCADE"), index=True)
    food_id: Mapped[int] = mapped_column(ForeignKey("foods.id"))
    grams_per_serving: Mapped[float] = mapped_column(Float)
    optional: Mapped[bool] = mapped_column(Boolean, server_default="false")
    # False면 장보기·알레르기에만 쓰고 영양 계산(열량·탄단지·1인분 무게)에서는 빼요.
    # 국물만 내고 건지는 멸치·다시마, 튀기고 남는 기름처럼 먹지 않는 재료예요.
    in_nutrition: Mapped[bool] = mapped_column(Boolean, server_default="true")
    # 파싱한 원래 재료 문자열 (검수용)
    raw_text: Mapped[str | None] = mapped_column(String(200))


class RecipeStep(Base):
    __tablename__ = "recipe_steps"

    dish_id: Mapped[int] = mapped_column(
        ForeignKey("dishes.id", ondelete="CASCADE"), primary_key=True
    )
    step_no: Mapped[int] = mapped_column(SmallInteger, primary_key=True)
    text: Mapped[str] = mapped_column(Text)
    image_url: Mapped[str | None] = mapped_column(String(500))


LOG_FOOD_KINDS = ("processed", "dish")


class LogFood(Base):
    """먹은 걸 기록할 때 찾는 완성 음식·가공식품 (식약처 가공식품·음식 표준데이터).

    식단 엔진은 쓰지 않아요 (엔진은 foods 재료로만 짜요). 사진·글 기록에서 메뉴 이름이
    재료로 쪼개기 어려운 제품(라면, 편의점 도시락, 피자 등)일 때 이 값을 써요.
    영양은 basis(100g 또는 100ml)당 값이에요.
    """

    __tablename__ = "log_foods"
    __table_args__ = (
        CheckConstraint(in_values("kind", LOG_FOOD_KINDS), name="kind"),
        # 이름 찾기 (app/name_search.py). name_grams 함수는 마이그레이션 0018이 만들어요
        Index("ix_log_foods_name_grams", text("name_grams(name_ko)"), postgresql_using="gin"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    code: Mapped[str] = mapped_column(String(40), unique=True)
    kind: Mapped[str] = mapped_column(String(12))
    name_ko: Mapped[str] = mapped_column(String(200), index=True)
    # 대표식품명 (예: 라면, 국/탕류, 기타 빵): 같은 종류끼리 묶어 찾을 때 써요
    category: Mapped[str | None] = mapped_column(String(100), index=True)
    food_group: Mapped[str | None] = mapped_column(String(100))
    maker: Mapped[str | None] = mapped_column(String(200))
    basis: Mapped[str] = mapped_column(String(8), server_default="100g")
    kcal: Mapped[float | None] = mapped_column(Float)
    protein: Mapped[float | None] = mapped_column(Float)
    carb: Mapped[float | None] = mapped_column(Float)
    fat: Mapped[float | None] = mapped_column(Float)
    sugar: Mapped[float | None] = mapped_column(Float)
    sodium_mg: Mapped[float | None] = mapped_column(Float)
    # 1회 섭취 참고량과 제품 전체 무게(g 또는 ml). 모르면 NULL
    serving_g: Mapped[float | None] = mapped_column(Float)
    package_g: Mapped[float | None] = mapped_column(Float)
    source_version: Mapped[str | None] = mapped_column(String(64))
