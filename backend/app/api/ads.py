"""보상형 광고: 표 받기와 AdMob 서버 측 확인(SSV) 콜백."""

from fastapi import APIRouter, Request, Response
from pydantic import BaseModel

from app.api.deps import SessionDep, UserDep
from app.services import ads, usage
from app.services.revenuecat import get_subscription, is_dev_account, is_premium

router = APIRouter(prefix="/ads", tags=["ads"])


class AdTokenOut(BaseModel):
    token: str


@router.post("/reward-token", response_model=AdTokenOut)
async def reward_token(user: UserDep, session: SessionDep) -> AdTokenOut:
    """광고를 보여 주기 전에 불러요. 오늘 더 만들 수 없으면 광고를 보기 전에 알려 줘요."""
    sub = await get_subscription(session, user.id)
    await usage.check_plan_left(session, user.id, is_premium(sub), is_dev_account(sub))
    return AdTokenOut(token=await ads.issue_token(session, user.id))


@router.get("/ssv", status_code=200, include_in_schema=False)
async def ssv_callback(request: Request, session: SessionDep) -> Response:
    """AdMob이 부르는 주소. 서명이 맞으면 200 (맞는 표가 없어도 200, 콘솔 확인 요청이에요)."""
    params = await ads.verify_callback(request.url.query, request.app.state.admob_keys)
    await ads.mark_verified(session, params)
    return Response(status_code=200)
