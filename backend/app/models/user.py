"""사용자와 결제 (명세서: 데이터 모델 > 사용자와 결제)."""

import uuid
from datetime import date, datetime

from sqlalchemy import (
    ARRAY,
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
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base, created_at_column, in_values

AUTH_PROVIDERS = ("kakao", "apple")
CONSENT_KINDS = ("terms", "privacy", "sensitive", "ai_transfer")
WORKOUT_TIMES = ("morning", "afternoon", "evening", "none")
# 목표 방향: 감량 / 유지 / 근력 / 벌크업 (메뉴 태그 용도_다이어트·유지·근력·벌크업과 짝)
GOAL_TYPES = ("diet", "maintain", "muscle", "bulk")
# 의견 종류: 불편해요 / 이런 게 있으면 좋겠어요 / 메뉴·영양이 이상해요 / 기타
FEEDBACK_KINDS = ("bug", "idea", "menu", "other")


class User(Base):
    """이메일·이름은 받지 않아요."""

    __tablename__ = "users"
    __table_args__ = (
        UniqueConstraint("auth_provider", "provider_sub"),
        CheckConstraint(in_values("auth_provider", AUTH_PROVIDERS), name="auth_provider"),
    )

    id: Mapped[uuid.UUID] = mapped_column(
        Uuid, primary_key=True, server_default=text("gen_random_uuid()")
    )
    auth_provider: Mapped[str] = mapped_column(String(16))
    provider_sub: Mapped[str] = mapped_column(String(255))
    created_at: Mapped[datetime] = created_at_column()
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class Profile(Base):
    """목표값. 키·몸무게는 서버에 저장하지 않아요 (앱에서만 계산)."""

    __tablename__ = "profiles"
    __table_args__ = (
        CheckConstraint("meals_per_day BETWEEN 2 AND 5", name="meals_per_day"),
        CheckConstraint("household_size BETWEEN 1 AND 6", name="household_size"),
    )

    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    kcal: Mapped[int] = mapped_column(Integer)
    protein_g: Mapped[float] = mapped_column(Float)
    carb_g: Mapped[float] = mapped_column(Float)
    fat_g: Mapped[float] = mapped_column(Float)
    meals_per_day: Mapped[int] = mapped_column(SmallInteger, server_default="3")
    household_size: Mapped[int] = mapped_column(SmallInteger, server_default="1")
    dislike_food_ids: Mapped[list[int]] = mapped_column(ARRAY(Integer), server_default=text("'{}'"))
    allergen_codes: Mapped[list[str]] = mapped_column(ARRAY(String), server_default=text("'{}'"))
    # 목표 방향 (GOAL_TYPES). 비어 있으면 숫자만 직접 넣은 거예요.
    goal_type: Mapped[str | None] = mapped_column(String(16))
    # 운동 시간대: morning / afternoon / evening / none (WORKOUT_TIMES)
    workout_time: Mapped[str | None] = mapped_column(String(16))
    # 고른 메뉴 분류(CUISINES). 비어 있으면 전부 써요.
    cuisines: Mapped[list[str]] = mapped_column(ARRAY(String), server_default=text("'{}'"))
    # 집에 늘 있는 기본 재료(쌀·간장 등). 장보기에서 빼고 "집에 있는지 확인"에만 보여요.
    # None이면 foods.is_pantry 기본 목록을 써요.
    pantry_food_ids: Mapped[list[int] | None] = mapped_column(ARRAY(Integer))
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class DishPref(Base):
    """메뉴 입맛 점수(-1~1). 가입할 때 고른 좋아요·별로, 바꾸기·먹은 메뉴로 고쳐요.

    계산은 planner/taste.py에 있어요.
    """

    __tablename__ = "dish_prefs"
    __table_args__ = (CheckConstraint("score BETWEEN -1 AND 1", name="score"),)

    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    dish_id: Mapped[int] = mapped_column(
        ForeignKey("dishes.id", ondelete="CASCADE"), primary_key=True
    )
    score: Mapped[float] = mapped_column(Float)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class Consent(Base):
    __tablename__ = "consents"
    __table_args__ = (CheckConstraint(in_values("kind", CONSENT_KINDS), name="kind"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    kind: Mapped[str] = mapped_column(String(16))
    version: Mapped[str] = mapped_column(String(32))
    agreed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class Subscription(Base):
    """RevenueCat 웹훅으로 갱신하는 캐시. 유료 확인은 항상 이 테이블 기준."""

    __tablename__ = "subscriptions"

    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    entitlement: Mapped[str] = mapped_column(String(32), server_default="premium")
    store: Mapped[str | None] = mapped_column(String(32))
    product_id: Mapped[str | None] = mapped_column(String(128))
    expires_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    status: Mapped[str] = mapped_column(String(32))
    # 카드 없이 받는 체험권이 끝나는 때. 한 번 받으면 지나도 남겨 둬요 (계정당 한 번).
    trial_expires_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class UsageCounter(Base):
    """무료 한도와 비용 보호. (user_id, day) 유일."""

    __tablename__ = "usage_counters"

    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    day: Mapped[date] = mapped_column(Date, primary_key=True)
    plans_generated: Mapped[int] = mapped_column(Integer, server_default="0")
    swaps: Mapped[int] = mapped_column(Integer, server_default="0")
    llm_calls: Mapped[int] = mapped_column(Integer, server_default="0")
    # 사진으로 먹은 메뉴 찾기 횟수 (구독, 하루 제한)
    photos: Mapped[int] = mapped_column(Integer, server_default="0")


class RefreshToken(Base):
    """refresh token은 해시만 저장해요."""

    __tablename__ = "refresh_tokens"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    token_hash: Mapped[str] = mapped_column(String(128), unique=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = created_at_column()


class Feedback(Base):
    """설정의 "의견 보내기". 탈퇴하면 같이 지워져요."""

    __tablename__ = "feedback"
    __table_args__ = (
        CheckConstraint(in_values("kind", FEEDBACK_KINDS), name="kind"),
        Index("ix_feedback_user_created", "user_id", "created_at"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    kind: Mapped[str] = mapped_column(String(16))
    text: Mapped[str] = mapped_column(String(1000))
    # android / ios
    platform: Mapped[str | None] = mapped_column(String(16))
    created_at: Mapped[datetime] = created_at_column()


class AdReward(Base):
    """보상형 광고 표. 앱이 광고를 보기 전에 받아 가고, AdMob 서버 측 확인(SSV)이 오면 확인돼요.

    Google에는 사용자 id 대신 이 표(token)만 custom_data로 보내요. 식단 하나에 한 번만 써요.
    """

    __tablename__ = "ad_rewards"

    token: Mapped[str] = mapped_column(String(64), primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    created_at: Mapped[datetime] = created_at_column()
    verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # AdMob 거래 번호. 같은 확인이 두 번 와도 한 번만 세요.
    transaction_id: Mapped[str | None] = mapped_column(String(128), unique=True)
    used_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
