"""로컬 개발 전용 로그인. APP_ENV가 local일 때만 라우터를 붙여요.

카카오·Apple 키 없이도 앱 화면을 확인하려고 둬요. 운영(production)에는 절대 붙지 않아요.
개발용 계정은 모든 기능을 점검할 수 있게 로그인할 때마다 유료(premium) 구독으로 맞추고,
식단 만들기·바꾸기 횟수 제한도 받지 않아요 (usage.py의 unlimited).
"""

from fastapi import APIRouter
from pydantic import BaseModel, Field

from app.api.auth import _login
from app.api.deps import SessionDep
from app.api.errors import ERROR_RESPONSES
from app.schemas.api import LoginResponse
from app.services.revenuecat import DEV_STORE, EntitlementState, save_state

router = APIRouter(prefix="/auth", tags=["dev"], responses=ERROR_RESPONSES)


class DevLogin(BaseModel):
    name: str = Field("local", min_length=1, max_length=32, pattern=r"^[a-z0-9_-]+$")


@router.post("/dev", response_model=LoginResponse)
async def login_dev(body: DevLogin, session: SessionDep) -> LoginResponse:
    # users.auth_provider 제약(kakao, apple)을 바꾸지 않으려고 kakao에 "dev:" 접두사로 둬요.
    out = await _login(session, "kakao", f"dev:{body.name}")
    await save_state(session, out.user.id, EntitlementState(True, None, DEV_STORE, DEV_STORE))
    await session.commit()
    return out
