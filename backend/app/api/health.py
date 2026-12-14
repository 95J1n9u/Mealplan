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


async def check_db(session: Annotated[AsyncSession, Depends(get_session)]) -> bool:
    try:
        await session.execute(text("SELECT 1"))
    except Exception:
        return False
    return True


@router.get("/health", response_model=HealthResponse)
async def health(response: Response, db_ok: Annotated[bool, Depends(check_db)]) -> HealthResponse:
    """서버와 DB 상태. DB에 못 붙으면 503을 돌려줘요."""
    if not db_ok:
        response.status_code = status.HTTP_503_SERVICE_UNAVAILABLE
        return HealthResponse(status="degraded", db="unavailable")
    return HealthResponse(status="ok", db="ok")
