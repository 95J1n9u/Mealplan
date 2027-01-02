"""내 정보: 프로필(목표), 동의, 구독 상태, 회원 탈퇴."""

from datetime import UTC, datetime, timedelta
from typing import Annotated

from fastapi import APIRouter, Depends, Response
from sqlalchemy import delete, func, select

from app.api.deps import SessionDep, UserDep, revenuecat
from app.api.errors import ERROR_RESPONSES, ApiError, limit_reached, not_found, validation_error
from app.auth.tokens import revoke_all
from app.config import get_settings
from app.display import food_label
from app.food_groups import choice_name
from app.models import Consent, Feedback, Food, Profile, User
from app.schemas.api import (
    ConsentIn,
    EntitlementsOut,
    FeedbackIn,
    FoodOut,
    PantryFoodOut,
    PantryIn,
    ProfileIn,
    ProfileOut,
)
from app.services.ads import ad_required
from app.services.dislikes import aisles_of, food_names
from app.services.plans import ai_plan_available, is_first_plan
from app.services.revenuecat import (
    get_subscription,
    is_dev_account,
    is_premium,
    on_trial,
    save_state,
    start_trial,
    trial_available,
)

router = APIRouter(prefix="/me", tags=["me"], responses=ERROR_RESPONSES)

# 저칼로리 안전 하한 (임시값). 숫자와 안내 문구는 영양사 검토 뒤 확정해요.
MIN_KCAL = 1200
# 한 사람이 하루(24시간)에 보낼 수 있는 의견 수 (도배 막기)
FEEDBACK_PER_DAY = 20


async def has_consent(session, user_id, kind: str) -> bool:
    row = await session.execute(
        select(Consent.id).where(Consent.user_id == user_id, Consent.kind == kind).limit(1)
    )
    return row.first() is not None


async def _profile_out(session, profile: Profile) -> ProfileOut:
    out = ProfileOut.model_validate(profile, from_attributes=True)
    ids = list(profile.dislike_food_ids or [])
    if ids:
        names = await food_names(session)
        aisles = await aisles_of(session, ids)
        out.dislike_foods = [
            FoodOut(id=i, name=name, aisle_code=aisles[i])
            for i in ids
            if (name := choice_name(i, names)) is not None
        ]
    return out


@router.get("/profile", response_model=ProfileOut)
async def get_profile(user: UserDep, session: SessionDep) -> ProfileOut:
    profile = await session.get(Profile, user.id)
    if profile is None:
        raise not_found("아직 목표를 입력하지 않았어요")
    return await _profile_out(session, profile)


@router.put("/profile", response_model=ProfileOut)
async def put_profile(body: ProfileIn, user: UserDep, session: SessionDep) -> ProfileOut:
    # 식단 목표와 알레르기는 민감할 수 있는 정보라서 따로 동의를 받아야 저장해요.
    if not await has_consent(session, user.id, "sensitive"):
        raise ApiError(403, "consent_required", "식단 목표 저장에 대한 동의가 필요해요")
    if body.kcal < MIN_KCAL:
        raise ApiError(
            422,
            "target_too_low",
            f"하루 {MIN_KCAL}kcal 아래 목표는 만들 수 없어요. 전문가와 상의해 주세요",
        )
    profile = await session.get(Profile, user.id)
    if profile is None:
        profile = Profile(user_id=user.id, **body.model_dump())
        session.add(profile)
    else:
        for k, v in body.model_dump().items():
            setattr(profile, k, v)
    await session.commit()
    await session.refresh(profile)
    return await _profile_out(session, profile)


@router.get("/consents", response_model=list[str])
async def get_consents(user: UserDep, session: SessionDep) -> list[str]:
    """동의한 항목 이름 (설정에서 선택 동의를 켜고 끌 때 써요)."""
    rows = await session.scalars(select(Consent.kind).where(Consent.user_id == user.id))
    return sorted(set(rows))


@router.post("/consents", status_code=204)
async def post_consent(body: ConsentIn, user: UserDep, session: SessionDep) -> Response:
    """agreed가 false면 그 동의를 거둬요 (기록을 지워요)."""
    if body.agreed:
        session.add(Consent(user_id=user.id, kind=body.type, version=body.version))
    else:
        await session.execute(
            delete(Consent).where(Consent.user_id == user.id, Consent.kind == body.type)
        )
    await session.commit()
    return Response(status_code=204)


async def _entitlements(session, user_id) -> EntitlementsOut:
    sub = await get_subscription(session, user_id)
    premium = is_premium(sub)
    user = await session.get(User, user_id)
    kakao_id = (
        user.provider_sub
        if user is not None
        and user.auth_provider == "kakao"
        and not user.provider_sub.startswith("dev:")
        else None
    )
    contact = get_settings().legal_contact.strip()
    return EntitlementsOut(
        kakao_id=kakao_id,
        contact=contact if "@" in contact else None,
        premium=premium,
        app_user_id=str(user_id),
        ai_plan_available=await ai_plan_available(session, user_id, premium),
        ad_required=ad_required(
            premium, is_dev_account(sub), await is_first_plan(session, user_id)
        ),
        expires_at=sub.expires_at if sub else None,
        product_id=sub.product_id if sub else None,
        trial_available=trial_available(sub),
        on_trial=on_trial(sub),
        trial_expires_at=sub.trial_expires_at if sub else None,
    )


@router.get("/entitlements", response_model=EntitlementsOut)
async def get_entitlements(user: UserDep, session: SessionDep) -> EntitlementsOut:
    return await _entitlements(session, user.id)


@router.post("/trial", response_model=EntitlementsOut)
async def use_trial(user: UserDep, session: SessionDep) -> EntitlementsOut:
    """프리미엄 7일 체험권 쓰기 (카드 없이, 계정당 한 번). 끝나면 저절로 무료로 돌아가요."""
    if not await start_trial(session, user.id):
        raise ApiError(409, "trial_used", "체험권은 한 번만 쓸 수 있어요")
    await session.commit()
    return await _entitlements(session, user.id)


@router.post("/entitlements/refresh", response_model=EntitlementsOut)
async def refresh_entitlements(
    user: UserDep, session: SessionDep, rc: Annotated[object, Depends(revenuecat)]
) -> EntitlementsOut:
    """결제 직후 웹훅이 늦을 수 있어서 RevenueCat에서 바로 다시 읽어요."""
    try:
        state = await rc.fetch(str(user.id))
    except Exception as e:  # noqa: BLE001
        raise ApiError(502, "store_unavailable", "구독 정보를 읽지 못했어요") from e
    if state is not None:
        await save_state(session, user.id, state)
        await session.commit()
    return await _entitlements(session, user.id)


@router.delete("", status_code=204)
async def delete_me(user: UserDep, session: SessionDep) -> Response:
    """계정과 연결된 개인 데이터를 모두 지워요 (식단, 프로필, 동의, 구독 캐시, 토큰).

    Apple 토큰 해지는 Apple 키 정보가 준비되는 M6에서 붙여요.
    """
    await revoke_all(session, user.id)
    await session.execute(delete(User).where(User.id == user.id))
    await session.commit()
    return Response(status_code=204)


# ── 의견 보내기 ─────────────────────────────────────────────────────


@router.post("/feedback", status_code=204)
async def send_feedback(body: FeedbackIn, user: UserDep, session: SessionDep) -> Response:
    """앱에서 보낸 의견을 모아 둬요. scripts.read_feedback으로 읽어요 (로그에는 글을 안 남겨요)."""
    since = datetime.now(UTC) - timedelta(days=1)
    sent = await session.scalar(
        select(func.count())
        .select_from(Feedback)
        .where(Feedback.user_id == user.id, Feedback.created_at >= since)
    )
    if sent >= FEEDBACK_PER_DAY:
        raise limit_reached("의견을 많이 보내 주셨어요. 내일 다시 보내 주세요")
    session.add(Feedback(user_id=user.id, kind=body.kind, text=body.text, platform=body.platform))
    await session.commit()
    return Response(status_code=204)


# ── 집에 있는 기본 재료 ─────────────────────────────────────────────


@router.get("/pantry", response_model=list[PantryFoodOut])
async def get_pantry(user: UserDep, session: SessionDep) -> list[PantryFoodOut]:
    """기본 재료 칩: 기본 목록 + 사용자가 찾아 넣은 재료. on이 켜진 것만 장보기에서 빼요."""
    profile = await session.get(Profile, user.id)
    chosen = None if profile is None else profile.pantry_food_ids
    defaults = list((await session.execute(select(Food).where(Food.is_pantry.is_(True)))).scalars())
    ids = {f.id for f in defaults}
    extra_ids = [i for i in (chosen or []) if i not in ids]
    extra = (
        list((await session.execute(select(Food).where(Food.id.in_(extra_ids)))).scalars())
        if extra_ids
        else []
    )
    on = set(chosen) if chosen is not None else ids
    out = [
        PantryFoodOut(
            id=f.id,
            name=food_label(f.name_ko),
            aisle_code=f.aisle_code,
            on=f.id in on,
            default=True,
        )
        for f in sorted(defaults, key=lambda f: (f.aisle_code, f.name_ko))
    ]
    out += [
        PantryFoodOut(
            id=f.id, name=food_label(f.name_ko), aisle_code=f.aisle_code, on=True, default=False
        )
        for f in extra
    ]
    return out


@router.put("/pantry", response_model=list[PantryFoodOut])
async def put_pantry(body: PantryIn, user: UserDep, session: SessionDep) -> list[PantryFoodOut]:
    profile = await session.get(Profile, user.id)
    if profile is None:
        raise ApiError(409, "profile_required", "먼저 목표를 입력해 주세요")
    ids = sorted(set(body.food_ids))
    if ids:
        found = set((await session.execute(select(Food.id).where(Food.id.in_(ids)))).scalars())
        if found != set(ids):
            raise validation_error("재료를 확인해 주세요")
    profile.pantry_food_ids = ids
    await session.commit()
    return await get_pantry(user, session)
