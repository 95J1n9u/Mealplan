"""API 요청·응답 모양. 앱(Flutter)의 모델은 이 스키마(/docs의 OpenAPI)에 맞춰요."""

import uuid
from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, Field

from app.allergens import ALLERGENS
from app.models.food import CUISINES, SLOT_ROLES
from app.models.user import CONSENT_KINDS, GOAL_TYPES, WORKOUT_TIMES

AllergenCode = Literal[tuple(ALLERGENS)]  # type: ignore[valid-type]
Cuisine = Literal[CUISINES]  # type: ignore[valid-type]
SlotRole = Literal[SLOT_ROLES]  # type: ignore[valid-type]
ConsentKind = Literal[CONSENT_KINDS]  # type: ignore[valid-type]
WorkoutTime = Literal[WORKOUT_TIMES]  # type: ignore[valid-type]
GoalType = Literal[GOAL_TYPES]  # type: ignore[valid-type]
MealState = Literal["planned", "locked", "eaten", "skipped"]

# ── 로그인 ──────────────────────────────────────────────────────────


class KakaoLogin(BaseModel):
    access_token: str = Field(min_length=1)


class AppleLogin(BaseModel):
    identity_token: str = Field(min_length=1)
    authorization_code: str | None = None


class RefreshRequest(BaseModel):
    refresh_token: str = Field(min_length=1)


class UserOut(BaseModel):
    id: uuid.UUID
    is_new: bool


class TokenPair(BaseModel):
    access_token: str
    refresh_token: str


class LoginResponse(TokenPair):
    user: UserOut


# ── 내 정보 ──────────────────────────────────────────────────────────


class ProfileIn(BaseModel):
    kcal: int = Field(ge=0, le=6000)
    protein_g: float = Field(ge=0, le=500)
    carb_g: float = Field(ge=0, le=1000)
    fat_g: float = Field(ge=0, le=400)
    meals_per_day: int = Field(3, ge=2, le=5)
    goal_type: GoalType | None = None
    workout_time: WorkoutTime | None = None
    household_size: int = Field(1, ge=1, le=6)
    allergen_codes: list[AllergenCode] = []
    dislike_food_ids: list[int] = Field([], max_length=50)
    cuisines: list[Cuisine] = []


class ProfileOut(ProfileIn):
    updated_at: datetime | None = None
    # 싫어하는 재료 이름 (화면 표시용). dislike_food_ids와 같은 재료예요.
    dislike_foods: list["FoodOut"] = []


class ConsentIn(BaseModel):
    type: ConsentKind
    version: str = Field(min_length=1, max_length=32)
    agreed: bool


class EntitlementsOut(BaseModel):
    premium: bool
    # RevenueCat에 로그인할 사용자 id (본인 것만). 결제를 이 id로 묶어서 웹훅이 사용자를 찾아요.
    app_user_id: str | None = None
    # 다음 식단을 AI로 만들 수 있는지 (무료는 첫 식단만). 아니면 규칙 식단이고 요청 메모를 안 써요.
    ai_plan_available: bool = True
    # 식단을 만들기 전에 보상형 광고를 봐야 하는지 (무료이고 서버에서 켰을 때)
    ad_required: bool = False
    expires_at: datetime | None = None
    product_id: str | None = None


# ── 입맛 (가입할 때 선호 메뉴 고르기) ───────────────────────────────


class TasteDishOut(BaseModel):
    id: int
    name: str
    slot_role: str
    cuisine: str
    # 메뉴 특징 몇 가지 (예: "닭고기 요리 · 볶음")
    hint: str


class TasteRoundOut(BaseModel):
    dishes: list[TasteDishOut]


class TasteIn(BaseModel):
    liked: list[int] = Field([], max_length=60)
    disliked: list[int] = Field([], max_length=60)


class TasteRoundIn(TasteIn):
    # 1단계에서 보여 준 메뉴 (2단계에 다시 안 나와요)
    shown: list[int] = Field([], max_length=60)


class TasteSummaryOut(BaseModel):
    likes: list[str]
    dislikes: list[str]
    # 점수가 있는 메뉴 수 (0이면 아직 안 고른 거예요)
    count: int = 0


class TastePreviewItem(BaseModel):
    name: str
    grams: float | None


class TastePreviewMeal(BaseModel):
    label: str
    items: list[TastePreviewItem]


class TastePreviewOut(TasteSummaryOut):
    meals: list[TastePreviewMeal]
    totals: "Nutrition"


# ── 재료와 메뉴 ──────────────────────────────────────────────────────


class FoodOut(BaseModel):
    id: int
    name: str
    aisle_code: str


class Nutrition(BaseModel):
    kcal: float
    protein_g: float
    carb_g: float
    fat_g: float


class DishOut(BaseModel):
    id: int
    name: str
    slot_role: str
    cuisine: str
    serving_g: float | None
    per_serving: Nutrition


class DishIngredientOut(BaseModel):
    food_id: int
    name: str
    grams: float
    # False면 국물만 내고 건지는 재료처럼 먹지 않는 재료예요 (영양 계산에서 빠짐)
    eaten: bool


class DishVideoOut(BaseModel):
    """요리 영상 (유튜브). 앱은 youtube_id로 유튜브 플레이어를 열어요."""

    youtube_id: str
    title: str
    channel: str


class DishDetail(DishOut):
    allergens: list[str]
    ingredients: list[DishIngredientOut]
    # 요리 탭에 보여 줄 조리 시간(분, 모르면 없음)과 만들기 난이도
    prep_minutes: int | None = None
    effort: Literal["easy", "normal", "hard"] = "normal"
    # 요리 영상. 아직 못 찾았으면 없음(앱은 '준비 중'을 보여줘요)
    video: DishVideoOut | None = None
    # 만드는 순서 글 (식약처 레시피에만 있어요). 앱은 영상이 없을 때 이 글을 보여줘요
    steps: list[str] = []


# ── 식단 ────────────────────────────────────────────────────────────


class MealPrepIn(BaseModel):
    """밀프렙: 반복할 끼니 번호(0부터, 하루 끼니 틀 순서)와 며칠분씩 만들지.

    냉동 보관 기준이라 최대 7일분이고, 반복 끼니에는 냉동 추천 메뉴만 넣어요.
    """

    slots: list[int] = Field(min_length=1, max_length=5)
    batch_days: int = Field(ge=2, le=7)


class PlanCreate(BaseModel):
    # days3: 3일 식단(무료), week: 7일 식단(유료)
    period: Literal["days3", "week"] = "days3"
    start_date: date
    request_note: str | None = Field(None, max_length=500)
    meal_prep: MealPrepIn | None = None
    # 점심은 도시락으로 싸 가기 좋은 메뉴(국물·면 없이)만 넣어요.
    lunchbox: bool = False
    # 만들기 쉬운 요리 위주로 짜요 (튀김·베이킹·김치 담그기 같은 손 많이 가는 메뉴는 빼요).
    easy_cooking: bool = True
    # 무료: 보상형 광고를 끝까지 보고 받은 표 (/v1/ads/reward-token, 서버 측 확인 뒤 써요)
    ad_token: str | None = Field(None, max_length=64)


class PlanCreated(BaseModel):
    plan_id: uuid.UUID
    status: str


class PlanSummary(BaseModel):
    id: uuid.UUID
    period: str
    start_date: date
    days: int
    status: str
    generator: str | None
    created_at: datetime


class ItemOut(BaseModel):
    id: int
    dish_id: int | None
    name: str
    portion: float
    grams: float | None
    nutrition: Nutrition
    # 생활 단위 양: 즉석밥 1개, 고등어 반 마리, 달걀 2개, 1인분 반 (직접 입력한 메뉴는 없음)
    amount_text: str | None = None


class MealOut(BaseModel):
    id: int
    slot_index: int
    label: str
    state: MealState
    totals: Nutrition
    items: list[ItemOut]


class DayOut(BaseModel):
    date: date
    targets: Nutrition
    totals: Nutrition
    within_tolerance: bool
    meals: list[MealOut]


class PlanOut(BaseModel):
    id: uuid.UUID
    period: str
    start_date: date
    status: str
    generator: str | None
    targets: Nutrition
    household_size: int
    request_note: str | None
    meal_prep: MealPrepIn | None = None
    lunchbox: bool = False
    easy_cooking: bool = False
    days: list[DayOut]


class DishItemIn(BaseModel):
    dish_id: int
    portion: float = Field(1.0, gt=0, le=5)


class CustomItemIn(BaseModel):
    custom_name: str = Field(min_length=1, max_length=100)
    kcal: float = Field(ge=0, le=5000)
    protein_g: float = Field(0, ge=0, le=500)
    carb_g: float = Field(0, ge=0, le=1000)
    fat_g: float = Field(0, ge=0, le=500)


class MealUpdate(BaseModel):
    state: MealState
    # 비우면 지금 메뉴를 그대로 둬요. 보내면 그 끼니의 메뉴를 이걸로 바꿔요.
    items: list[DishItemIn | CustomItemIn] | None = Field(None, max_length=8)


class CarryOver(BaseModel):
    date: date
    protein_g: float
    message: str


class MealUpdateOut(BaseModel):
    day: DayOut
    carry_over: CarryOver | None
    shopping_changed: bool


class AlternativeOut(BaseModel):
    dish: DishOut
    portion: float
    day_totals: Nutrition
    within_tolerance: bool


class AlternativesOut(BaseModel):
    item_id: int
    alternatives: list[AlternativeOut]


class SwapIn(BaseModel):
    item_id: int
    dish_id: int


class SwapOut(BaseModel):
    day: DayOut
    shopping_changed: bool


class ShoppingItemOut(BaseModel):
    id: int
    food_id: int
    name: str
    need_g: float
    buy_label: str | None
    buy_qty: float | None
    leftover_g: float | None
    checked: bool
    status: str
    # 한 주에 조금만(MINOR_NEED_G 미만) 쓰는 재료: 앱에서 따로 접어 보여줘요.
    minor: bool = False
    # 앞 식단에서 사고 남아 넘겨받은 재료면 그 재료를 먹을 수 있는 마지막 날
    carried_until: date | None = None
    # 일주일 안에 상할 수 있는 재료의 보관 안내 (예: "3일 안에 먹기")
    keep_tip: str | None = None
    # 살 양 글자 (예: "10구", "중간 공기(210g) × 3", "정육 코너 400g")
    buy_text: str | None = None
    # 낱개로 파는 재료(달걀)의 필요량·남는 양 글자 (예: "8구"). 없으면 g으로 보여줘요.
    need_text: str | None = None
    leftover_text: str | None = None


class AisleGroup(BaseModel):
    aisle_code: str
    aisle_name: str
    items: list[ShoppingItemOut]


class ShoppingWeek(BaseModel):
    week_index: int
    aisles: list[AisleGroup]
    # 소금·간장처럼 수량 없이 "집에 있는지 확인"만 하는 재료
    pantry: list[ShoppingItemOut]


class ShoppingListOut(BaseModel):
    plan_id: uuid.UUID
    weeks: list[ShoppingWeek]


class LeftoverOut(BaseModel):
    name: str
    grams: float
    last_day: date


class NextLeftoversOut(BaseModel):
    """이 식단이 끝난 다음 날 이어서 만들면 넘겨 쓸 남은 재료 (많은 순)"""

    start_date: date
    items: list[LeftoverOut]


class CheckIn(BaseModel):
    checked: bool


ProfileOut.model_rebuild()
TastePreviewOut.model_rebuild()
