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
    body = res.json()
    assert body["status"] == "ok" and body["db"] == "ok"
    assert body["videos"] is None or isinstance(body["videos"], int)
    assert body["menus"] is None or isinstance(body["menus"], int)


async def test_health_db_down():
    res = await _get_health(db_ok=False)
    assert res.status_code == 503
    out = res.json()
    assert (out.pop("status"), out.pop("db")) == ("degraded", "unavailable")
    assert set(out.values()) == {None}


async def test_legal_pages_fill_operator(monkeypatch):
    import httpx

    from app.config import get_settings
    from app.main import create_app

    monkeypatch.setattr(get_settings(), "legal_operator", "테스트<운영자>")
    async with httpx.AsyncClient(
        transport=httpx.ASGITransport(app=create_app()), base_url="http://test"
    ) as c:
        privacy = await c.get("/legal/privacy")
        terms = await c.get("/legal/terms")
        missing = await c.get("/legal/other")
    assert privacy.status_code == 200 and "text/html" in privacy.headers["content-type"]
    assert "테스트&lt;운영자&gt;" in privacy.text and "{operator}" not in privacy.text
    assert "Anthropic" in privacy.text and "키, 몸무게, 나이" in privacy.text
    assert "의학적 진단" in terms.text and "{contact}" not in terms.text
    assert missing.status_code == 422


async def test_video_descriptions_file(monkeypatch, tmp_path):
    from app.api import video_notes

    path = tmp_path / "video_descriptions.csv"
    monkeypatch.setattr(video_notes, "OUT", path)
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
        missing = await c.get("/video-descriptions.csv")
        path.write_text("dish,video_id\n궁보계정,abc\n", encoding="utf-8")
        found = await c.get("/video-descriptions.csv")
    assert missing.status_code == 404
    assert found.status_code == 200 and "궁보계정" in found.text
