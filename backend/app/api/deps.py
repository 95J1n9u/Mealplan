"""공통 의존성: DB 세션, 로그인한 사용자, 바꿔 끼울 수 있는 외부 연결."""

from typing import Annotated

from fastapi import Depends, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.errors import unauthorized
from app.auth.tokens import read_access_token
from app.db import get_session
from app.models import User
from app.services.plans import PlanEnv

SessionDep = Annotated[AsyncSession, Depends(get_session)]

_bearer = HTTPBearer(auto_error=False)


async def current_user(
    session: SessionDep,
    creds: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
) -> User:
    if creds is None or creds.scheme.lower() != "bearer":
        raise unauthorized()
    user_id = read_access_token(creds.credentials)
    user = await session.get(User, user_id)
    if user is None or user.deleted_at is not None:
        raise unauthorized()
    return user


UserDep = Annotated[User, Depends(current_user)]


def plan_env(request: Request) -> PlanEnv:
    return request.app.state.plan_env


PlanEnvDep = Annotated[PlanEnv, Depends(plan_env)]


def verifiers(request: Request) -> dict:
    return request.app.state.verifiers


def revenuecat(request: Request):
    return request.app.state.revenuecat
