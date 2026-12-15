import pytest

from app.config import Settings


@pytest.mark.parametrize(
    "given",
    [
        "postgres://u:p@host:5432/db",
        "postgresql://u:p@host:5432/db",
        "postgresql+asyncpg://u:p@host:5432/db",
    ],
)
def test_database_url_uses_asyncpg(given):
    # 호스팅이 주는 드라이버 없는 주소도 asyncpg 주소로 바뀌어요.
    settings = Settings(database_url=given, _env_file=None)
    assert settings.database_url == "postgresql+asyncpg://u:p@host:5432/db"
