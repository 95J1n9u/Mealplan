"""RevenueCat 웹훅. Authorization 헤더를 설정한 비밀값과 비교해요."""

import hmac
import uuid
from typing import Annotated

from fastapi import APIRouter, Body, Header, Response

from app.api.deps import SessionDep
from app.api.errors import unauthorized
from app.config import get_settings
from app.models import User
from app.services.revenuecat import save_state, state_from_event

router = APIRouter(prefix="/webhooks", tags=["webhooks"])


@router.post("/revenuecat", status_code=200)
async def revenuecat_webhook(
    session: SessionDep,
    payload: Annotated[dict, Body()],
    authorization: Annotated[str | None, Header()] = None,
) -> Response:
    secret = get_settings().revenuecat_webhook_auth
    expected = secret.get_secret_value() if secret else ""
    if not expected or not hmac.compare_digest((authorization or "").encode(), expected.encode()):
        raise unauthorized("웹훅 인증값이 맞지 않아요")
    event = payload.get("event") or {}
    ids = [event.get("app_user_id"), *(event.get("aliases") or [])]
    user = None
    for raw in ids:
        try:
            user = await session.get(User, uuid.UUID(str(raw)))
        except ValueError:
            continue
        if user is not None:
            break
    # 모르는 사용자(익명 ID 등)는 무시하고 200을 돌려줘요. 아니면 RevenueCat이 계속 다시 보내요.
    if user is not None and event.get("type") != "TEST":
        await save_state(session, user.id, state_from_event(event))
        await session.commit()
    return Response(status_code=200)
