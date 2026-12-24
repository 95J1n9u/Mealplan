"""보상형 광고 (AdMob). 무료 사용자는 광고를 끝까지 보고 3일 식단을 만들어요.

흐름: 앱이 표(token)를 받아요 → 광고를 보여 줄 때 custom_data로 표를 넣어요 →
광고를 끝까지 보면 AdMob이 우리 서버(/v1/ads/ssv)에 서명한 확인을 보내요 →
서명이 맞으면 표를 확인됨으로 바꿔요 → 앱이 그 표로 식단을 만들어요.

Google에는 사용자 id를 보내지 않고 표만 보내요. 서명 확인 방법은 AdMob 문서
"서버 측 확인 콜백 확인"을 따라요:
signature 앞까지의 질의 문자열을 ECDSA(P-256, SHA-256)로 확인해요.
"""

import base64
import logging
import secrets
import time
import uuid
from datetime import UTC, datetime, timedelta
from urllib.parse import parse_qsl

import httpx
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.serialization import load_pem_public_key
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.errors import ApiError
from app.config import get_settings
from app.models import AdReward

log = logging.getLogger(__name__)

VERIFIER_KEYS_URL = "https://www.gstatic.com/admob/reward/verifier-keys.json"
KEYS_CACHE_S = 24 * 3600
TIMEOUT_S = 5.0
# 표는 받은 뒤 이 시간 안에 써야 해요
TOKEN_TTL = timedelta(hours=1)


class AdmobKeys:
    """AdMob 확인 공개키. 하루 동안 기억하고, 모르는 key_id가 오면 다시 받아요."""

    def __init__(self) -> None:
        self._keys: dict[int, ec.EllipticCurvePublicKey] = {}
        self._fetched_at = 0.0

    async def _fetch(self) -> None:
        async with httpx.AsyncClient(timeout=TIMEOUT_S) as client:
            r = await client.get(VERIFIER_KEYS_URL)
            r.raise_for_status()
        keys = {}
        for k in r.json().get("keys", []):
            keys[int(k["keyId"])] = load_pem_public_key(k["pem"].encode())
        self._keys = keys
        self._fetched_at = time.monotonic()

    async def get(self, key_id: int) -> ec.EllipticCurvePublicKey | None:
        stale = time.monotonic() - self._fetched_at > KEYS_CACHE_S
        if stale or key_id not in self._keys:
            try:
                await self._fetch()
            except (httpx.HTTPError, ValueError, KeyError) as e:
                log.warning("AdMob 공개키를 받지 못했어요: %s", type(e).__name__)
        return self._keys.get(key_id)


def ad_required(premium: bool, unlimited: bool, first_plan: bool = False) -> bool:
    """무료 사용자가 식단을 만들 때 광고를 봐야 하는지. 유료·개발용 계정은 광고 없이 만들어요.

    첫 식단은 광고 없이 만들어요. 앱을 써 보기도 전에 광고부터 보면 떠나기 쉬워요.
    """
    return get_settings().ad_reward_required and not premium and not unlimited and not first_plan


def _b64url(s: str) -> bytes:
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


async def verify_callback(raw_query: str, keys: AdmobKeys) -> dict[str, str]:
    """SSV 질의 문자열의 서명을 확인하고 값들을 돌려줘요. 틀리면 ApiError(400)."""
    marker = "&signature="
    cut = raw_query.find(marker)
    if cut < 0:
        raise ApiError(400, "bad_signature", "서명이 없어요")
    message = raw_query[:cut].encode()
    params = dict(parse_qsl(raw_query, keep_blank_values=True))
    try:
        key_id = int(params["key_id"])
        signature = _b64url(params["signature"])
    except (KeyError, ValueError) as e:
        raise ApiError(400, "bad_signature", "서명 값을 읽지 못했어요") from e
    key = await keys.get(key_id)
    if key is None:
        raise ApiError(400, "bad_signature", "모르는 키예요")
    try:
        key.verify(signature, message, ec.ECDSA(hashes.SHA256()))
    except InvalidSignature as e:
        raise ApiError(400, "bad_signature", "서명이 맞지 않아요") from e
    return params


async def issue_token(session: AsyncSession, user_id: uuid.UUID) -> str:
    token = secrets.token_urlsafe(24)
    session.add(AdReward(token=token, user_id=user_id, created_at=datetime.now(UTC)))
    await session.commit()
    return token


async def mark_verified(session: AsyncSession, params: dict[str, str]) -> bool:
    """확인된 광고 시청을 표에 적어요. 맞는 표가 없으면 False (콘솔의 확인 요청 등)."""
    token = params.get("custom_data") or ""
    tx = params.get("transaction_id") or None
    row = await session.get(AdReward, token, with_for_update=True) if token else None
    if row is None:
        return False
    if row.verified_at is None:
        if tx is not None:
            dup = await session.scalar(select(AdReward).where(AdReward.transaction_id == tx))
            if dup is not None:
                return False
        row.verified_at = datetime.now(UTC)
        row.transaction_id = tx
        await session.commit()
    return True


async def use_token(session: AsyncSession, user_id: uuid.UUID, token: str | None) -> None:
    """식단을 만들 때 확인된 표 하나를 써요.

    아직 확인이 안 왔으면 ad_pending이에요 (앱이 잠시 뒤 다시 보내요).
    """
    row = (
        await session.scalar(
            select(AdReward)
            .where(AdReward.token == token, AdReward.user_id == user_id)
            .with_for_update()
        )
        if token
        else None
    )
    now = datetime.now(UTC)
    if row is None or row.used_at is not None or now - row.created_at > TOKEN_TTL:
        raise ApiError(403, "ad_required", "광고를 보고 식단을 만들 수 있어요")
    if row.verified_at is None:
        raise ApiError(409, "ad_pending", "광고 확인을 기다리고 있어요")
    row.used_at = now
