import asyncio
import time
from logging.config import fileConfig

from sqlalchemy import pool, text
from sqlalchemy.engine import Connection
from sqlalchemy.ext.asyncio import async_engine_from_config

from alembic import context
from app.config import get_settings
from app.models import Base

# DB 주소는 alembic.ini가 아니라 여기서 app.config(환경변수 DATABASE_URL)로 넣어요.
# alembic.ini에는 한글을 쓰지 않아요. 윈도우에서 Alembic이 그 파일을 cp949로 읽어서 깨져요.
config = context.config
config.set_main_option("sqlalchemy.url", get_settings().database_url)

if config.config_file_name is not None:
    fileConfig(config.config_file_name)

target_metadata = Base.metadata


def run_migrations_offline() -> None:
    context.configure(
        url=config.get_main_option("sqlalchemy.url"),
        target_metadata=target_metadata,
        literal_binds=True,
        dialect_opts={"paramstyle": "named"},
    )
    with context.begin_transaction():
        context.run_migrations()


# 배포 두 개가 겹치면 마이그레이션도 같이 돌아서 한쪽이 실패해요 (2026-12-25).
# 그래서 앞 배포를 잠깐 기다려요.
# 끝없이 기다리면 서버가 못 켜지니까, 1분이 지나면 그냥 해요.
MIGRATION_LOCK = 20261225
LOCK_WAIT_S = 60


def do_run_migrations(connection: Connection) -> None:
    until = time.monotonic() + LOCK_WAIT_S
    while not connection.scalar(text("SELECT pg_try_advisory_lock(:k)"), {"k": MIGRATION_LOCK}):
        if time.monotonic() > until:
            break
        time.sleep(1)
    # 다른 연결에 막히면 말없이 멈추지 말고 오류로 끝내서 로그에 남겨요
    connection.execute(text("SET lock_timeout = '60s'"))
    connection.commit()
    context.configure(connection=connection, target_metadata=target_metadata)
    with context.begin_transaction():
        context.run_migrations()


async def run_migrations_online() -> None:
    connectable = async_engine_from_config(
        config.get_section(config.config_ini_section, {}),
        prefix="sqlalchemy.",
        poolclass=pool.NullPool,
    )
    async with connectable.connect() as connection:
        await connection.run_sync(do_run_migrations)
    await connectable.dispose()


if context.is_offline_mode():
    run_migrations_offline()
else:
    asyncio.run(run_migrations_online())
