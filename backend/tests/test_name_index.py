"""이름 색인을 서버가 켜진 뒤 뒤에서 만들기 (app/name_index.py). 배포 때 만들면 서버가 못 켜져요."""

import asyncio

import pytest
from sqlalchemy import text
from sqlalchemy.ext.asyncio import create_async_engine
from sqlalchemy.pool import NullPool

import app.name_index as ni
from app.config import get_settings


@pytest.fixture
async def engine():
    e = create_async_engine(get_settings().database_url, poolclass=NullPool)
    yield e
    await e.dispose()


async def _valid(engine) -> bool | None:
    async with engine.connect() as c:
        return await c.scalar(ni._VALID, {"i": ni.INDEX})


async def test_build_makes_missing_index_once(engine):
    async with engine.begin() as c:
        await c.execute(text(f"DROP INDEX IF EXISTS {ni.INDEX}"))
    assert await _valid(engine) is None
    # 서버 두 대가 같이 켜져도 하나만 만들어요
    done = await asyncio.gather(ni.build(engine), ni.build(engine))
    assert any(done)
    assert await _valid(engine) is True
    assert await ni.build(engine) is True


async def test_build_replaces_broken_index(engine):
    async with engine.begin() as c:
        # 만들다 끊긴 색인처럼 못 쓰는 상태로 바꿔요
        await c.execute(
            text("UPDATE pg_index SET indisvalid = false WHERE indexrelid = to_regclass(:i)"),
            {"i": ni.INDEX},
        )
    assert await _valid(engine) is False
    assert await ni.build(engine) is True
    assert await _valid(engine) is True


async def test_build_cuts_connection_left_by_cancelled_deploy(engine, monkeypatch):
    """취소된 배포가 함수·색인을 만들다 만 채로 잠금을 쥐고 있어도 색인을 만들어요."""
    async with engine.begin() as c:
        await c.execute(text(f"DROP INDEX IF EXISTS {ni.INDEX}"))
    monkeypatch.setattr(ni, "LEFTOVER_S", 0)
    left = await engine.connect()
    await left.exec_driver_sql(ni.CREATE_FUNCTION)  # 확정하지 않고 둬요
    try:
        assert await asyncio.wait_for(ni.build(engine), 50) is True
        assert await _valid(engine) is True
    finally:
        await left.invalidate()
        await left.close()
