from httpx import ASGITransport, AsyncClient

from app.api.health import check_db
from app.main import app


async def _get_health(db_ok: bool):
    app.dependency_overrides[check_db] = lambda: db_ok
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            return await client.get("/health")
    finally:
        app.dependency_overrides.clear()


async def test_health_ok():
    res = await _get_health(db_ok=True)
    assert res.status_code == 200
    assert res.json() == {"status": "ok", "db": "ok"}


async def test_health_db_down():
    res = await _get_health(db_ok=False)
    assert res.status_code == 503
    assert res.json() == {"status": "degraded", "db": "unavailable"}
