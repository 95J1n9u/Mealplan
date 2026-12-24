"""보상형 광고: AdMob 서버 측 확인(SSV) 서명과 무료 식단 만들기 흐름."""

import base64
from urllib.parse import quote, urlencode

import pytest
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import ec
from sqlalchemy import update

from app.api.errors import ApiError
from app.config import get_settings
from app.models import UsageCounter
from app.services import ads
from app.services.usage import today_kst
from tests.test_api import api, catalog  # noqa: F401  (픽스처)

KEY_ID = 1234
PRIVATE = ec.generate_private_key(ec.SECP256R1())


class FakeKeys:
    async def get(self, key_id):
        return PRIVATE.public_key() if key_id == KEY_ID else None


def signed_query(custom_data: str, tx: str = "tx-1", key=PRIVATE) -> str:
    """AdMob처럼 signature와 key_id를 맨 뒤에 붙인 질의 문자열."""
    body = urlencode(
        {
            "ad_network": "5450213213286189855",
            "ad_unit": "1234567890",
            "custom_data": custom_data,
            "reward_amount": "1",
            "reward_item": "Reward",
            "timestamp": "1507770365237823",
            "transaction_id": tx,
        },
        quote_via=quote,
    )
    sig = key.sign(body.encode(), ec.ECDSA(hashes.SHA256()))
    b64 = base64.urlsafe_b64encode(sig).decode().rstrip("=")
    return f"{body}&signature={b64}&key_id={KEY_ID}"


async def test_verify_callback_checks_signature():
    params = await ads.verify_callback(signed_query("abc"), FakeKeys())
    assert params["custom_data"] == "abc"
    # 값을 바꾸면 서명이 안 맞아요
    tampered = signed_query("abc").replace("custom_data=abc", "custom_data=xyz")
    with pytest.raises(ApiError):
        await ads.verify_callback(tampered, FakeKeys())
    other = ec.generate_private_key(ec.SECP256R1())
    with pytest.raises(ApiError):
        await ads.verify_callback(signed_query("abc", key=other), FakeKeys())
    with pytest.raises(ApiError):
        await ads.verify_callback("custom_data=abc", FakeKeys())


@pytest.fixture
def ads_on(monkeypatch):
    monkeypatch.setattr(get_settings(), "ad_reward_required", True)
    monkeypatch.setattr(ads.AdmobKeys, "get", FakeKeys.get)


async def test_free_plan_needs_verified_ad(api, ads_on):  # noqa: F811
    await api.login()
    await api.setup_profile()
    # 첫 식단은 광고 없이 만들어요
    assert (await api.c.get("/v1/me/entitlements")).json()["ad_required"] is False
    await api.make_plan("days3")
    assert (await api.c.get("/v1/me/entitlements")).json()["ad_required"] is True
    start = today_kst().isoformat()
    body = {"period": "days3", "start_date": start}

    r = await api.c.post("/v1/plans", json=body)
    assert r.status_code == 403 and r.json()["error"]["code"] == "ad_required"

    token = (await api.c.post("/v1/ads/reward-token")).json()["token"]
    # 아직 AdMob 확인이 안 왔어요
    r = await api.c.post("/v1/plans", json={**body, "ad_token": token})
    assert r.status_code == 409 and r.json()["error"]["code"] == "ad_pending"

    # 서명이 틀리거나 없는 확인은 200만 주고 아무것도 바꾸지 않아요 (콘솔 URL 확인 요청)
    bad = signed_query(token).replace("reward_amount=1", "reward_amount=9")
    assert (await api.c.get(f"/v1/ads/ssv?{bad}")).status_code == 200
    assert (await api.c.get("/v1/ads/ssv")).status_code == 200
    r = await api.c.post("/v1/plans", json={**body, "ad_token": token})
    assert r.status_code == 409 and r.json()["error"]["code"] == "ad_pending"
    assert (await api.c.get(f"/v1/ads/ssv?{signed_query(token)}")).status_code == 200
    # 같은 확인이 다시 와도 괜찮아요
    assert (await api.c.get(f"/v1/ads/ssv?{signed_query(token)}")).status_code == 200
    # 모르는 표(콘솔의 확인 요청)도 서명만 맞으면 200
    assert (await api.c.get(f"/v1/ads/ssv?{signed_query('', tx='t2')}")).status_code == 200

    r = await api.c.post("/v1/plans", json={**body, "ad_token": token})
    assert r.status_code == 202, r.text
    await api.run_pending()
    # 표는 한 번만 써요
    r = await api.c.post("/v1/plans", json={**body, "ad_token": token})
    assert r.status_code == 403 and r.json()["error"]["code"] == "ad_required"


async def test_other_users_token_is_refused(api, ads_on):  # noqa: F811
    await api.login("a")
    token = (await api.c.post("/v1/ads/reward-token")).json()["token"]
    await api.c.get(f"/v1/ads/ssv?{signed_query(token)}")
    await api.login("b")
    await api.setup_profile()
    await api.make_plan("days3")  # 첫 식단은 광고 없이
    r = await api.c.post(
        "/v1/plans",
        json={"period": "days3", "start_date": today_kst().isoformat(), "ad_token": token},
    )
    assert r.status_code == 403


async def test_no_ad_when_daily_limit_used(api, db_session, ads_on):  # noqa: F811
    await api.login()
    await api.setup_profile()
    await api.c.post("/v1/ads/reward-token")  # 오늘 사용량 줄을 만들어요
    await db_session.execute(
        update(UsageCounter).where(UsageCounter.day == today_kst()).values(plans_generated=2)
    )
    # 광고를 보기 전에 오늘 다 만들었다고 알려 줘요
    r = await api.c.post("/v1/ads/reward-token")
    assert r.status_code == 429 and r.json()["error"]["code"] == "limit_reached"


async def test_ads_off_by_default(api):  # noqa: F811
    await api.login()
    await api.setup_profile()
    assert (await api.c.get("/v1/me/entitlements")).json()["ad_required"] is False
    plan = await api.make_plan("days3")
    assert len(plan["days"]) == 3
