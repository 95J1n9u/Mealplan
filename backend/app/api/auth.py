"""로그인: 카카오·Apple 토큰을 확인하고 서버 토큰을 발급해요."""

from typing import Annotated

from fastapi import APIRouter, Depends
from sqlalchemy import select

from app.api.deps import SessionDep, verifiers
from app.api.errors import ERROR_RESPONSES
from app.auth.tokens import issue_access_token, issue_refresh_token, rotate_refresh_token
from app.config import get_settings
from app.models import User
from app.schemas.api import (
    AppleLogin,
    KakaoLogin,
    LoginResponse,
    RefreshRequest,
    TokenPair,
    UserOut,
)
from app.services.revenuecat import (
    DEV_STORE,
    EntitlementState,
    get_subscription,
    is_dev_account,
    save_state,
)

router = APIRouter(prefix="/auth", tags=["auth"], responses=ERROR_RESPONSES)


def tester_ids() -> set[str]:
    raw = get_settings().tester_kakao_ids
    return {x.strip() for x in raw.split(",") if x.strip()}


async def sync_tester(session, user_id, kakao_sub: str) -> None:
    """점검용 계정(TESTER_KAKAO_IDS)이면 프리미엄으로, 목록에서 빠졌으면 되돌려요.

    개발용 로그인과 같은 가짜 스토어(dev)로 둬서 사용량 제한·광고도 없어요.
    진짜 결제(스토어가 dev가 아닌 구독)는 건드리지 않아요.
    """
    sub = await get_subscription(session, user_id)
    if kakao_sub in tester_ids():
        await save_state(session, user_id, EntitlementState(True, None, DEV_STORE, DEV_STORE))
    elif is_dev_account(sub):
        await save_state(session, user_id, EntitlementState(False, None, None, None))
    else:
        return
    await session.commit()


async def _login(session, provider: str, sub: str) -> LoginResponse:
    user = (
        await session.execute(
            select(User).where(User.auth_provider == provider, User.provider_sub == sub)
        )
    ).scalar_one_or_none()
    is_new = user is None
    if user is None:
        user = User(auth_provider=provider, provider_sub=sub)
        session.add(user)
        await session.flush()
    refresh = await issue_refresh_token(session, user.id)
    await session.commit()
    return LoginResponse(
        access_token=issue_access_token(user.id),
        refresh_token=refresh,
        user=UserOut(id=user.id, is_new=is_new),
    )


@router.post("/kakao", response_model=LoginResponse)
async def login_kakao(
    body: KakaoLogin, session: SessionDep, v: Annotated[dict, Depends(verifiers)]
) -> LoginResponse:
    sub = await v["kakao"].verify(body.access_token)
    out = await _login(session, "kakao", sub)
    await sync_tester(session, out.user.id, sub)
    return out


@router.post("/apple", response_model=LoginResponse)
async def login_apple(
    body: AppleLogin, session: SessionDep, v: Annotated[dict, Depends(verifiers)]
) -> LoginResponse:
    sub = await v["apple"].verify(body.identity_token)
    return await _login(session, "apple", sub)


@router.post("/refresh", response_model=TokenPair)
async def refresh(body: RefreshRequest, session: SessionDep) -> TokenPair:
    user_id, new_refresh = await rotate_refresh_token(session, body.refresh_token)
    user = await session.get(User, user_id)
    if user is None or user.deleted_at is not None:
        from app.api.errors import unauthorized

        raise unauthorized()
    await session.commit()
    return TokenPair(access_token=issue_access_token(user_id), refresh_token=new_refresh)
