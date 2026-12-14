"""로그인: 카카오·Apple 토큰을 확인하고 서버 토큰을 발급해요."""

from typing import Annotated

from fastapi import APIRouter, Depends
from sqlalchemy import select

from app.api.deps import SessionDep, verifiers
from app.api.errors import ERROR_RESPONSES
from app.auth.tokens import issue_access_token, issue_refresh_token, rotate_refresh_token
from app.models import User
from app.schemas.api import (
    AppleLogin,
    KakaoLogin,
    LoginResponse,
    RefreshRequest,
    TokenPair,
    UserOut,
)

router = APIRouter(prefix="/auth", tags=["auth"], responses=ERROR_RESPONSES)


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
    return await _login(session, "kakao", sub)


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
