"""log_foods 이름 색인(app/name_search.py)을 서버가 켜진 뒤 뒤에서 만들어요.

운영 DB는 작아서 41만 줄 색인을 만드는 데 오래 걸려요. 배포할 때 만들면 서버가 못 켜져요
(2026-12-25). 다 만들기 전에는 검색이 색인 없이 예전처럼 표를 훑어요.
"""

import asyncio
import logging

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession

log = logging.getLogger(__name__)

INDEX = "ix_log_foods_name_grams"
LOCK = 20261226
RETRY_S = 600

_VALID = text("SELECT indisvalid FROM pg_index WHERE indexrelid = to_regclass(:i)")
# 한 번 만들어진 색인은 없어지지 않으니 기억해 둬요
_ready = False


async def grams_ready(session: AsyncSession) -> bool:
    """이름 색인을 써도 되는지. 없거나 만드는 중이면 False."""
    global _ready
    if not _ready:
        _ready = bool(await session.scalar(_VALID, {"i": INDEX}))
    return _ready


async def build(engine: AsyncEngine) -> bool:
    """색인이 없으면 만들어요. 끝났으면 True, 다른 서버가 만드는 중이면 False."""
    async with engine.connect() as c:
        # CONCURRENTLY: 만드는 동안에도 표를 읽고 쓸 수 있어요. 트랜잭션 밖에서만 돼요
        await c.execution_options(isolation_level="AUTOCOMMIT")
        if await c.scalar(_VALID, {"i": INDEX}):
            return True
        if not await c.scalar(text("SELECT pg_try_advisory_lock(:k)"), {"k": LOCK}):
            return False
        try:
            valid = await c.scalar(_VALID, {"i": INDEX})
            if valid is False:
                # 만들다 끊긴 색인은 못 써요. 지우고 다시 만들어요
                await c.execute(text(f"DROP INDEX CONCURRENTLY IF EXISTS {INDEX}"))
            if not valid:
                log.warning("음식 이름 색인 만들기 시작")
                await c.execute(
                    text(
                        f"CREATE INDEX CONCURRENTLY {INDEX} "
                        "ON log_foods USING gin (name_grams(name_ko))"
                    )
                )
                # 식 색인은 통계가 있어야 바로 쓰여요
                await c.execute(text("ANALYZE log_foods"))
                log.warning("음식 이름 색인 만들기 끝")
            return True
        finally:
            await c.execute(text("SELECT pg_advisory_unlock(:k)"), {"k": LOCK})


async def build_when_idle(engine: AsyncEngine, delay_s: float = 20) -> None:
    """서버가 켜지고 조금 뒤에 만들어요. 실패해도 서버는 그대로 돌고, 나중에 다시 해 봐요."""
    await asyncio.sleep(delay_s)
    while True:
        try:
            if await build(engine):
                return
        except Exception as e:  # noqa: BLE001 — 색인이 없어도 검색은 돼요
            log.warning("음식 이름 색인 만들기 실패: %s", type(e).__name__)
        await asyncio.sleep(RETRY_S)
