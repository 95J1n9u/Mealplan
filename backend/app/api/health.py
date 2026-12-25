import contextlib
import os
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, Response, status
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.db import get_session

router = APIRouter(tags=["health"])


class HealthResponse(BaseModel):
    status: Literal["ok", "degraded"]
    db: Literal["ok", "unavailable"]
    # 요리 영상이 붙은 메뉴 수 (배포 뒤 영상 자동 채우기가 도는지 밖에서 확인용). 표가 없으면 없음
    videos: int | None = None
    # 식단에 쓰는 메뉴 수 (배포 때 catalog_seed sync가 새 메뉴를 넣었는지 밖에서 확인용)
    menus: int | None = None
    # 지금 도는 코드의 커밋 앞 7자리 (Render가 넣어 주는 값). 로컬에선 없음
    version: str | None = None


async def check_db(session: Annotated[AsyncSession, Depends(get_session)]) -> bool:
    try:
        await session.execute(text("SELECT 1"))
    except Exception:
        return False
    return True


@router.get("/health", response_model=HealthResponse)
async def health(
    response: Response,
    db_ok: Annotated[bool, Depends(check_db)],
    session: Annotated[AsyncSession, Depends(get_session)],
) -> HealthResponse:
    """서버와 DB 상태. DB에 못 붙으면 503을 돌려줘요."""
    if not db_ok:
        response.status_code = status.HTTP_503_SERVICE_UNAVAILABLE
        return HealthResponse(status="degraded", db="unavailable")
    try:
        videos = await session.scalar(text("SELECT count(*) FROM dish_videos WHERE status = 'ok'"))
        menus = await session.scalar(text("SELECT count(*) FROM dishes WHERE status = 'reviewed'"))
    except Exception:  # noqa: BLE001 — 마이그레이션 전이면 표가 없어요
        with contextlib.suppress(Exception):
            await session.rollback()
        videos = menus = None
    version = os.environ.get("RENDER_GIT_COMMIT", "")[:7] or None
    return HealthResponse(status="ok", db="ok", videos=videos, menus=menus, version=version)
