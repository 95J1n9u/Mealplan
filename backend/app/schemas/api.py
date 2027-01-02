"""API 요청·응답 모양. 앱(Flutter)의 모델은 이 스키마(/docs의 OpenAPI)에 맞춰요."""

import uuid
from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from app.allergens import ALLERGENS
from app.models.food import CUISINES, SLOT_ROLES
from app.models.user import CONSENT_KINDS, GOAL_TYPES, WORKOUT_TIMES

AllergenCode = Literal[tuple(ALLERGENS)]  # type: ignore[valid-type]
Cuisine = Literal[CUISINES]  # type: ignore[valid-type]
SlotRole = Literal[SLOT_ROLES]  # type: ignore[valid-type]
ConsentKind = Literal[CONSENT_KINDS]  # type: ignore[valid-type]
WorkoutTime = Literal[WORKOUT_TIMES]  # type: ignore[valid-type]
GoalType = Literal[GOAL_TYPES]  # type: ignore[valid-type]
MealState = Literal["planned", "locked", "eaten", "skipped", "log"]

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


class FeedbackIn(BaseModel):
    """앱 설정의 의견 보내기"""

    model_config = ConfigDict(str_strip_whitespace=True)

    kind: Literal["bug", "idea", "menu", "other"]
    text: str = Field(min_length=1, max_length=1000)
    platform: Literal["android", "ios"] | None = None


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
    # 카드 없이 받는 체험권: 받을 수 있는지, 체험 중인지, 언제 끝나는지
    trial_available: bool = False
    on_trial: bool = False
    trial_expires_at: datetime | None = None
    # 본인 카카오 회원번호 (개발 빌드 설정에서 점검용 계정 등록할 때 보여줘요)
    kakao_id: str | None = None
    # 앱 설정 "문의하기"가 메일을 보낼 주소 (LEGAL_CONTACT, 약관에 나오는 것과 같은 주소)
    contact: str | None = None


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


class PhotoIn(BaseModel):
    # 앱이 줄여서 보낸 사진 (긴 변 1024px, JPEG). 서버에 저장하지 않아요.
    image_b64: str = Field(max_length=2_100_000)
    media_type: str = "image/jpeg"


class WeeklyReportOut(BaseModel):
    days: int
    recorded_days: int
    protein_days: int
    avg_kcal: float
    avg_protein: float
    target_kcal: float
    target_protein: float
    skipped_meals: int
    tips: list[str]
    recorded_meals: int = 0
    total_meals: int = 0


class EatenSearchOut(BaseModel):
    """먹은 메뉴 고르기 검색 결과. 우리 메뉴는 dish_id로, 식약처 음식·제품은 영양값으로 적어요."""

    # home: 우리 메뉴(집밥) / dish: 식당·배달 음식 / processed: 편의점·가공식품
    group: Literal["home", "dish", "processed"]
    dish_id: int | None = None
    name: str
    maker: str | None = None
    # 1인분(또는 1개·1봉) 영양. 양은 묻지 않고 이만큼 먹었다고 쳐요.
    per_serving: Nutrition
    serving_g: float | None = None


class EatOutOut(BaseModel):
    """외식 메뉴 룰렛에 넣을 메뉴 하나. 영양은 식당 1인분 어림값이에요."""

    name: str
    category: str
    per_serving: Nutrition
    serving_g: float | None = None


class RecentItemOut(BaseModel):
    """최근에 먹은 메뉴 하나. 우리 메뉴는 dish_id, 나머지는 그때 적은 이름과 영양이에요."""

    dish_id: int | None = None
    name: str
    portion: float
    nutrition: Nutrition


class RecentMealOut(BaseModel):
    """최근에 먹은 끼니. 누르면 이 메뉴 그대로 다시 기록해요."""

    slot_label: str
    date: date
    items: list[RecentItemOut]


class DishIngredientOut(BaseModel):
    food_id: int
    name: str
    grams: float
    # False면 국물만 내고 건지는 재료처럼 먹지 않는 재료예요 (영양 계산에서 빠짐)
    eaten: bool
    # 부엌 단위(큰술·개·쪽·장)와 그 단위 하나의 g. 앱이 먹을 양에 맞춰 "간장 1큰술"처럼 적어요
    unit: str | None = None
    unit_g: float | None = None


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
    # 만드는 순서 글. 검수한 메뉴에는 모두 있어요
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
    # "먹고 기록" 끼니 번호: 앱이 짜지 않고 먹은 걸 적는 끼니. None이면 아침이 있으면 아침.
    log_slots: list[int] | None = None
    # 먹고 기록 끼니 중 "거의 안 먹어요" (비워 둘 몫 0)
    skip_slots: list[int] = Field(default_factory=list)
    # 1인 가구: 저녁을 2인분 만들어 다음 날 점심에 먹어요 (도시락이면 싸 가요)
    solo: bool = True
    # 첫날: 냉장고에 있는 주재료 이름(/v1/main-ingredients). 양은 안 묻고 이걸 먼저 쓰게 짜요.
    have_items: list[str] = Field(default_factory=list, max_length=30)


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
    # 재료를 쓰는 만큼의 값(원, 어림)과 값을 몰라서 뺀 재료. 모르는 재료가 많으면 없어요.
    cost_won: int | None = None
    cost_missing: list[str] = []


class ExtraOut(BaseModel):
    """식단에 없는 음식(간식·야식 등) 하나"""

    id: int
    slot_label: str
    dish_id: int | None
    name: str
    portion: float
    nutrition: Nutrition


class DayOut(BaseModel):
    date: date
    targets: Nutrition
    # 식단 끼니 + 식단에 없는 음식(extras)
    totals: Nutrition
    within_tolerance: bool
    meals: list[MealOut]
    extras: list[ExtraOut] = []
    # 단백질이 모자랄 것 같으면 간식 권고 (메뉴는 바꾸지 않아요)
    advice: "AdviceOut | None" = None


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


class ExtrasIn(BaseModel):
    """식단에 없는 음식 더하기. 끼니 이름은 "최근 먹은 것"을 보여 줄 때만 써요."""

    items: list[DishItemIn | CustomItemIn] = Field(min_length=1, max_length=8)
    slot_label: str = Field("간식", min_length=1, max_length=16)


class CarryOver(BaseModel):
    date: date
    protein_g: float
    message: str


class AdviceOut(BaseModel):
    short_g: float
    message: str


class MealUpdateOut(BaseModel):
    day: DayOut
    # 예전 앱 호환용. 이제 단백질을 다음 날로 넘기지 않아요 (언제나 None)
    carry_over: CarryOver | None = None
    shopping_changed: bool
    # 짜 준 끼니를 안 먹어서 이날부터 식단을 다시 짰어요
    replanned_from: date | None = None
    # 다시 짜면서 내일 도시락이 없어졌어요
    lunchbox_gone: bool = False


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
    # 이만큼 사면 드는 돈(원, 어림). 값을 모르거나 이미 산 재료면 없어요.
    price_won: int | None = None


class AisleGroup(BaseModel):
    aisle_code: str
    aisle_name: str
    items: list[ShoppingItemOut]


class ShoppingWeek(BaseModel):
    week_index: int
    aisles: list[AisleGroup]
    # 소금·간장처럼 수량 없이 "집에 있는지 확인"만 하는 재료
    pantry: list[ShoppingItemOut]
    # 다 사면 드는 돈(원, 어림. 기본 재료와 넘겨받은 재료는 빼요)과 값을 모르는 재료
    cost_won: int | None = None
    cost_missing: list[str] = []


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


DayOut.model_rebuild()


class FridgeItemOut(BaseModel):
    food_id: int
    name: str
    aisle_code: str
    # 양은 보여 주지 않아요: 넉넉히 / 조금
    plenty: bool
    # 오늘·내일까지 쓰는 게 좋아요
    use_first: bool
    # 냉동해 두면 더 오래 둘 수 있어요
    freezable: bool


class FridgeOut(BaseModel):
    plan_id: uuid.UUID
    items: list[FridgeItemOut]


class FridgeMark(BaseModel):
    # true: 다 썼어요/버렸어요, false: 잘못 눌렀어요 (되돌리기)
    gone: bool


class PantryFoodOut(BaseModel):
    id: int
    name: str
    aisle_code: str
    on: bool
    # 기본 목록(foods.is_pantry)에 있는 재료인지. 아니면 사용자가 찾아 넣은 재료예요.
    default: bool


class PantryIn(BaseModel):
    food_ids: list[int] = Field(max_length=200)


class PhotoFoodOut(BaseModel):
    """사진에서 찾은 음식 하나. 이름·양 단계·위치는 AI, 영양은 options의 DB 값이에요."""

    name: str  # 보이는 그대로의 이름 (예: 매운 돈코츠 라멘)
    search: str  # DB에서 찾은 이름 (예: 라면)
    portion: float  # AI가 고른 양 단계(적게 0.7·보통 1·많이 1.5)를 인분으로
    box: list[float] | None = None  # 사진 위 위치 [왼, 위, 오른, 아래] 0~1
    options: list[EatenSearchOut]  # 맞는 DB 메뉴 후보, 첫째가 가장 맞아요


class PhotoOut(BaseModel):
    names: list[str]
    options: list[EatenSearchOut]
    foods: list[PhotoFoodOut] = []
    # 예전 앱 호환으로만 남겨요 (횟수 제한은 없어졌어요)
    left_today: int | None = None


class CoachTurn(BaseModel):
    role: Literal["user", "assistant"]
    text: str = Field(max_length=4000)


class CoachIn(BaseModel):
    """앱이 가진 최근 대화. 서버는 저장하지 않아요."""

    messages: list[CoachTurn] = Field(min_length=1, max_length=40)


class CoachOut(BaseModel):
    reply: str
    # 답하려고 본 것 (예: 오늘 식단과 기록 참고). 말풍선 위에 작게 보여 줘요.
    used: list[str] = []
