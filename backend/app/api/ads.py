"""보상형 광고: 표 받기와 AdMob 서버 측 확인(SSV) 콜백."""

import logging

from fastapi import APIRouter, Request, Response
from pydantic import BaseModel

from app.api.deps import SessionDep, UserDep
from app.api.errors import ApiError
from app.services import ads, usage
from app.services.revenuecat import get_subscription, is_dev_account, is_premium

log = logging.getLogger(__name__)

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
    """AdMob이 부르는 주소. 언제나 200이고, 서명이 맞을 때만 표를 확인됨으로 바꿔요.

    AdMob 콘솔의 "URL 확인" 요청은 서명이 없거나 맞지 않을 수 있어서 400을 주면 콘솔에서
    저장이 안 돼요. 서명이 틀린 요청은 아무것도 바꾸지 않으니 200을 줘도 안전해요.
    """
    try:
        params = await ads.verify_callback(request.url.query, request.app.state.admob_keys)
    except ApiError as e:
        log.warning("AdMob 확인 요청의 서명을 받지 않았어요: %s", e.message)
        return Response(status_code=200)
    await ads.mark_verified(session, params)
    return Response(status_code=200)
