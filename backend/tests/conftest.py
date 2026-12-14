import pytest
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession, create_async_engine

from app.config import get_settings


@pytest.fixture
async def db_session():
    """실제 PostgreSQL 세션. 테스트가 끝나면 모두 되돌려요.

    DB가 없으면(docker compose를 안 띄웠으면) 건너뛰어요. CI에서는 항상 돌아요.
    """
    engine = create_async_engine(get_settings().database_url)
    try:
        conn = await engine.connect()
    except Exception as e:  # noqa: BLE001
        await engine.dispose()
        pytest.skip(f"DB에 연결할 수 없어요: {type(e).__name__}")
    trans = await conn.begin()
    try:
        await conn.scalar(text("SELECT version_num FROM alembic_version"))
    except Exception:  # noqa: BLE001
        await trans.rollback()
        await conn.close()
        await engine.dispose()
        pytest.skip("마이그레이션이 안 돼 있어요: uv run alembic upgrade head")
    # 앱의 SessionLocal과 같게 commit 뒤에도 값을 다시 읽지 않아요.
    session = AsyncSession(
        bind=conn, join_transaction_mode="create_savepoint", expire_on_commit=False
    )
    try:
        yield session
    finally:
        await session.close()
        await trans.rollback()
        await conn.close()
        await engine.dispose()
