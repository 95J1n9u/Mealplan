"""log_foods 이름 색인(app/name_search.py)을 서버가 켜진 뒤 뒤에서 만들어요.

운영 DB는 작아서 41만 줄 색인을 만드는 데 오래 걸려요. 배포할 때 만들면 서버가 못 켜져요
(2026-12-25). 다 만들기 전에는 검색이 색인 없이 예전처럼 표를 훑어요.
"""

import asyncio
import logging

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession

log = logging.getLogger(__name__)

# 소문자·띄어쓰기 없는 이름의 두 글자 조각 + "마지막 글자$" (한 글자로 찾을 때)
CREATE_FUNCTION = """
CREATE OR REPLACE FUNCTION name_grams(name text) RETURNS text[]
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT array_agg(DISTINCT substr(s, i, 2)) || (right(s, 1) || '$')
    FROM (SELECT replace(lower(name), ' ', '') AS s) AS x,
         generate_series(1, greatest(length(s) - 1, 1)) AS i
    GROUP BY s
$$
"""

INDEX = "ix_log_foods_name_grams"
LOCK = 20261226
RETRY_S = 600

_VALID = text("SELECT indisvalid FROM pg_index WHERE indexrelid = to_regclass(:i)")
# 취소된 배포가 색인을 만들다 만 채로 남긴 연결. 잠금을 쥐고 있어서 다음 배포와 이 작업을 막아요.
# 우리 색인을 만들던 것만, 10분 넘게 멈춰 있을 때만 끊어요.
_LEFTOVER = text(
    """
    SELECT pg_terminate_backend(pid) FROM pg_stat_activity
    WHERE pid <> pg_backend_pid() AND datname = current_database() AND usename = current_user
      AND query ~* '^\\s*(CREATE (OR REPLACE )?FUNCTION name_grams|CREATE INDEX (IF NOT EXISTS )?'
                   'ix_log_foods_name_grams|ANALYZE log_foods)'
      AND state <> 'idle' AND xact_start < now() - make_interval(secs => :s)
    """
)
LEFTOVER_S = 600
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
            # 다른 연결에 막히면 끝없이 기다리지 않고 나중에 다시 해요
            await c.execute(text("SET lock_timeout = '60s'"))
            cut = (await c.execute(_LEFTOVER, {"s": LEFTOVER_S})).scalars().all()
            if cut:
                log.warning("취소된 배포가 남긴 연결 %d개를 끊었어요", len(cut))
            valid = await c.scalar(_VALID, {"i": INDEX})
            if valid is False:
                # 만들다 끊긴 색인은 못 써요. 지우고 다시 만들어요
                await c.execute(text(f"DROP INDEX CONCURRENTLY IF EXISTS {INDEX}"))
            if not valid:
                log.warning("음식 이름 색인 만들기 시작")
                await c.exec_driver_sql(CREATE_FUNCTION)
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
            # 연결을 풀에 돌려주지 않고 닫아요. 잠금과 lock_timeout이 같이 없어져요
            await c.invalidate()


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
