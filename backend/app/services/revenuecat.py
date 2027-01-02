"""RevenueCat: 구독 상태를 subscriptions 테이블에 맞춰 둬요.

- 웹훅(POST /v1/webhooks/revenuecat): Authorization 헤더를 설정한 비밀값과 비교한 뒤 반영해요.
- 결제 직후 앱이 POST /v1/me/entitlements/refresh를 부르면 REST API로 다시 읽어요.
- 서버의 유료 확인은 항상 subscriptions 기준이에요. 앱이 보내는 값은 믿지 않아요.
"""

import uuid
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from typing import Protocol

import httpx
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import get_settings
from app.models import Subscription

ENTITLEMENT = "premium"
SUBSCRIBER_URL = "https://api.revenuecat.com/v1/subscribers/{app_user_id}"
TIMEOUT_S = 5.0
# 권한을 끝내는 웹훅 이벤트. 그 밖의 이벤트는 만료 시각으로 판단해요.
ENDING_EVENTS = {"EXPIRATION"}


@dataclass
class EntitlementState:
    active: bool
    expires_at: datetime | None
    product_id: str | None
    store: str | None


class RevenueCatClient(Protocol):
    async def fetch(self, app_user_id: str) -> EntitlementState | None: ...


class RevenueCatRest:
    async def fetch(self, app_user_id: str) -> EntitlementState | None:
        key = get_settings().revenuecat_secret_key
        if not key:
            return None
        async with httpx.AsyncClient(timeout=TIMEOUT_S) as client:
            r = await client.get(
                SUBSCRIBER_URL.format(app_user_id=app_user_id),
                headers={"Authorization": f"Bearer {key.get_secret_value()}"},
            )
        r.raise_for_status()
        sub = r.json().get("subscriber", {})
        ent = sub.get("entitlements", {}).get(ENTITLEMENT)
        if not ent:
            return EntitlementState(False, None, None, None)
        expires = _parse_time(ent.get("expires_date"))
        product = ent.get("product_identifier")
        store = sub.get("subscriptions", {}).get(product or "", {}).get("store")
        active = expires is None or expires > datetime.now(UTC)
        return EntitlementState(active, expires, product, store)


def _parse_time(value: str | None) -> datetime | None:
    if not value:
        return None
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


# 개발용 로그인(app/api/dev.py)이 쓰는 가짜 스토어 이름. 이 계정은 사용량 제한을 받지 않아요.
DEV_STORE = "dev"


def is_dev_account(sub: Subscription | None) -> bool:
    """개발용 로그인 계정인지 (APP_ENV=local에서만 만들어져요)."""
    return sub is not None and sub.store == DEV_STORE


def is_paid(sub: Subscription | None, now: datetime | None = None) -> bool:
    """스토어에서 구독 중인지 (체험권은 빼고)."""
    now = now or datetime.now(UTC)
    if sub is None or sub.entitlement != ENTITLEMENT or sub.status != "active":
        return False
    return sub.expires_at is None or sub.expires_at > now


# 체험권: 카드 없이 7일 동안 프리미엄 기능을 모두 써요. 저절로 결제되지 않고 그냥 끝나요.
TRIAL_DAYS = 7


def on_trial(sub: Subscription | None, now: datetime | None = None) -> bool:
    """체험 중인지. 체험하다 구독하면 구독으로 봐요."""
    now = now or datetime.now(UTC)
    if sub is None or sub.trial_expires_at is None or is_paid(sub, now):
        return False
    return sub.trial_expires_at > now


def trial_available(sub: Subscription | None) -> bool:
    """체험권을 받을 수 있는지: 계정당 한 번, 구독한 적이 없을 때만."""
    return sub is None or (sub.trial_expires_at is None and sub.product_id is None)


def is_premium(sub: Subscription | None, now: datetime | None = None) -> bool:
    """프리미엄 기능을 쓸 수 있는지 (구독 중이거나 체험 중)."""
    return is_paid(sub, now) or on_trial(sub, now)


async def start_trial(session: AsyncSession, user_id: uuid.UUID) -> bool:
    """체험권을 써요. 이미 썼거나 구독한 적이 있으면 False."""
    await session.execute(
        insert(Subscription)
        .values(user_id=user_id, entitlement=ENTITLEMENT, status="inactive")
        .on_conflict_do_nothing()
    )
    sub = (
        await session.execute(
            select(Subscription)
            .where(Subscription.user_id == user_id)
            .with_for_update()
            .execution_options(populate_existing=True)
        )
    ).scalar_one()
    if not trial_available(sub):
        return False
    sub.trial_expires_at = datetime.now(UTC) + timedelta(days=TRIAL_DAYS)
    await session.flush()
    return True


async def get_subscription(session: AsyncSession, user_id: uuid.UUID) -> Subscription | None:
    return (
        await session.execute(select(Subscription).where(Subscription.user_id == user_id))
    ).scalar_one_or_none()


async def save_state(session: AsyncSession, user_id: uuid.UUID, state: EntitlementState) -> None:
    sub = await get_subscription(session, user_id)
    if sub is None:
        sub = Subscription(user_id=user_id, entitlement=ENTITLEMENT, status="inactive")
        session.add(sub)
    sub.status = "active" if state.active else "inactive"
    sub.expires_at = state.expires_at
    sub.product_id = state.product_id
    sub.store = state.store
    await session.flush()


def state_from_event(event: dict) -> EntitlementState:
    """웹훅 이벤트 하나를 권한 상태로 바꿔요."""
    ms = event.get("expiration_at_ms")
    expires = datetime.fromtimestamp(ms / 1000, UTC) if ms else None
    ent_ids = event.get("entitlement_ids") or []
    has_ent = ENTITLEMENT in ent_ids or not ent_ids
    active = (
        has_ent
        and event.get("type") not in ENDING_EVENTS
        and (expires is None or expires > datetime.now(UTC))
    )
    return EntitlementState(active, expires, event.get("product_id"), event.get("store"))
