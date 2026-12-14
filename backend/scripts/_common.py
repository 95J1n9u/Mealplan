"""스크립트 공통: 경로와 DB 세션."""

import asyncio
from collections.abc import Awaitable, Callable
from pathlib import Path

from sqlalchemy.ext.asyncio import AsyncSession

from app.db import SessionLocal, engine

REPO_ROOT = Path(__file__).resolve().parents[2]
DATA_DIR = REPO_ROOT / "data"
RAW_DIR = DATA_DIR / "raw"
REVIEW_DIR = DATA_DIR / "review"


def run_db[T](work: Callable[[AsyncSession], Awaitable[T]], *, commit: bool = True) -> T:
    """세션 하나로 작업을 돌리고, commit=False면 끝에 되돌려요 (미리보기)."""

    async def main() -> T:
        try:
            async with SessionLocal() as session:
                result = await work(session)
                if commit:
                    await session.commit()
                else:
                    await session.rollback()
                return result
        finally:
            await engine.dispose()

    return asyncio.run(main())
