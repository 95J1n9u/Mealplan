"""식단과 장보기 (명세서: 데이터 모델 > 식단과 장보기)."""

import uuid
from datetime import date, datetime
from typing import Any

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    SmallInteger,
    String,
    UniqueConstraint,
    Uuid,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base, created_at_column, in_values

# days3: 무료 3일, week: 유료 7일. month(4주)는 예전 식단에만 남아 있어요 (새로 만들지 않아요).
PLAN_PERIODS = ("days3", "week", "month")
PLAN_DAYS = {"days3": 3, "week": 7, "month": 28}
PLAN_STATUSES = ("generating", "ready", "failed")
PLAN_GENERATORS = ("llm", "rules")
MEAL_STATES = ("planned", "locked", "eaten", "skipped", "log")
SHOPPING_STATUSES = ("needed", "leftover", "not_needed")


class Plan(Base):
    __tablename__ = "plans"
    __table_args__ = (
        CheckConstraint(in_values("period", PLAN_PERIODS), name="period"),
        CheckConstraint(in_values("status", PLAN_STATUSES), name="status"),
        CheckConstraint(f"generator IS NULL OR {in_values('generator', PLAN_GENERATORS)}", "gen"),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        Uuid, primary_key=True, server_default=text("gen_random_uuid()")
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    period: Mapped[str] = mapped_column(String(8))
    start_date: Mapped[date] = mapped_column(Date)
    days: Mapped[int] = mapped_column(SmallInteger)
    status: Mapped[str] = mapped_column(String(16), server_default="generating")
    generator: Mapped[str | None] = mapped_column(String(8))
    # 만든 당시 목표
    targets_snapshot: Mapped[dict[str, Any]] = mapped_column(JSONB)
    household_size: Mapped[int] = mapped_column(SmallInteger, server_default="1")
    request_note: Mapped[str | None] = mapped_column(String(100))
    llm_model: Mapped[str | None] = mapped_column(String(64))
    created_at: Mapped[datetime] = created_at_column()
    # 사용자가 지운 식단. 끼니·장보기는 지우고 이 줄만 남겨요
    # (무료 AI 첫 식단 체험을 이미 썼는지 알아야 해서).
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class PlanMeal(Base):
    """끼니 하나. 하루 합계는 date로 묶어서 계산해요 (plan_days 테이블 없음)."""

    __tablename__ = "plan_meals"
    __table_args__ = (
        UniqueConstraint("plan_id", "date", "slot_index"),
        CheckConstraint(in_values("state", MEAL_STATES), name="state"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    plan_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("plans.id", ondelete="CASCADE"))
    date: Mapped[date] = mapped_column(Date)
    slot_index: Mapped[int] = mapped_column(SmallInteger)
    slot_label: Mapped[str] = mapped_column(String(16))
    state: Mapped[str] = mapped_column(String(8), server_default="planned")
    # 식단과 다르게 먹은 끼니(먹고 기록, 다르게 먹었어요). 이미 먹은 거라 장보기에 재료를 안 넣어요.
    off_plan: Mapped[bool] = mapped_column(Boolean, server_default=text("false"))
    totals: Mapped[dict[str, Any] | None] = mapped_column(JSONB)


class PlanMealItem(Base):
    """직접 입력한 메뉴는 dish_id 없이 숫자만."""

    __tablename__ = "plan_meal_items"
    __table_args__ = (
        CheckConstraint("dish_id IS NOT NULL OR custom_name IS NOT NULL", name="dish_or_custom"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    plan_meal_id: Mapped[int] = mapped_column(
        ForeignKey("plan_meals.id", ondelete="CASCADE"), index=True
    )
    dish_id: Mapped[int | None] = mapped_column(ForeignKey("dishes.id"))
    custom_name: Mapped[str | None] = mapped_column(String(100))
    portion: Mapped[float] = mapped_column(Float, server_default="1")
    grams: Mapped[float | None] = mapped_column(Float)
    kcal: Mapped[float] = mapped_column(Float)
    protein_g: Mapped[float] = mapped_column(Float)
    carb_g: Mapped[float] = mapped_column(Float)
    fat_g: Mapped[float] = mapped_column(Float)


class ExtraFood(Base):
    """식단에 없는 음식(간식·야식 등) 하나. 식단이 아니라 사용자와 날짜에 묶어요."""

    __tablename__ = "extra_foods"
    __table_args__ = (
        CheckConstraint("dish_id IS NOT NULL OR custom_name IS NOT NULL", name="dish_or_custom"),
        Index("ix_extra_foods_user_date", "user_id", "date"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    date: Mapped[date] = mapped_column(Date)
    slot_label: Mapped[str] = mapped_column(String(16), server_default="간식")
    dish_id: Mapped[int | None] = mapped_column(ForeignKey("dishes.id"))
    custom_name: Mapped[str | None] = mapped_column(String(100))
    portion: Mapped[float] = mapped_column(Float, server_default="1")
    grams: Mapped[float | None] = mapped_column(Float)
    kcal: Mapped[float] = mapped_column(Float)
    protein_g: Mapped[float] = mapped_column(Float)
    carb_g: Mapped[float] = mapped_column(Float)
    fat_g: Mapped[float] = mapped_column(Float)
    created_at: Mapped[datetime] = created_at_column()


class ShoppingItem(Base):
    """식단이 바뀌면 다시 계산하고, checked는 유지해요."""

    __tablename__ = "shopping_items"
    __table_args__ = (CheckConstraint(in_values("status", SHOPPING_STATUSES), name="status"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    plan_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("plans.id", ondelete="CASCADE"), index=True
    )
    # 한 달 식단은 주마다 목록을 따로 만들어요 (0부터).
    week_index: Mapped[int] = mapped_column(SmallInteger, server_default="0")
    food_id: Mapped[int] = mapped_column(ForeignKey("foods.id"))
    need_g: Mapped[float] = mapped_column(Float)
    buy_label: Mapped[str | None] = mapped_column(String(64))
    buy_qty: Mapped[float | None] = mapped_column(Float)
    aisle_code: Mapped[str] = mapped_column(ForeignKey("aisles.code"))
    checked: Mapped[bool] = mapped_column(Boolean, server_default="false")
    status: Mapped[str] = mapped_column(String(16), server_default="needed")
    leftover_g: Mapped[float | None] = mapped_column(Float)
    # 앞 식단에서 사고 남아 넘겨받은 줄이면 처음 산 날. 보관 기간을 이 날부터 세요.
    bought_on: Mapped[date | None] = mapped_column(Date)
    # 냉장고에서 "다 썼어요/버렸어요"를 누른 날. 냉장고 짐작과 다음 식단 넘기기에서 빼요.
    gone_on: Mapped[date | None] = mapped_column(Date)


class LlmCall(Base):
    """AI 호출 기록. 개인정보와 요청 원문은 넣지 않아요."""

    __tablename__ = "llm_calls"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    plan_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("plans.id", ondelete="SET NULL"), index=True
    )
    model: Mapped[str] = mapped_column(String(64))
    input_tokens: Mapped[int | None] = mapped_column(Integer)
    output_tokens: Mapped[int | None] = mapped_column(Integer)
    cache_read_tokens: Mapped[int | None] = mapped_column(Integer)
    latency_ms: Mapped[int | None] = mapped_column(Integer)
    status: Mapped[str] = mapped_column(String(32))
    created_at: Mapped[datetime] = created_at_column()
