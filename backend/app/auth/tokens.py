"""서버 토큰: access token은 JWT 1시간, refresh token은 무작위 값 30일.

refresh token은 해시만 refresh_tokens에 저장하고, 쓸 때마다 새 것으로 바꿔요.
이미 바꾼(폐기한) refresh token이 다시 오면 도난으로 보고 그 사용자의 refresh token을 모두 폐기해요.
"""

import hashlib
import secrets
import uuid
from datetime import UTC, datetime, timedelta

import jwt
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.errors import unauthorized
from app.config import get_settings
from app.models import RefreshToken

ACCESS_TTL = timedelta(hours=1)
REFRESH_TTL = timedelta(days=30)
ALGORITHM = "HS256"
# 내 컴퓨터에서 JWT_SECRET을 비워 뒀을 때만 쓰는 값. 운영에서는 JWT_SECRET이 꼭 있어야 해요.
_LOCAL_SECRET = "local-dev-only-not-a-secret-0123456789abcdef"


def _secret() -> str:
    settings = get_settings()
    key = settings.jwt_secret.get_secret_value() if settings.jwt_secret else ""
    if key:
        return key
    if settings.app_env in ("local", "test"):
        return _LOCAL_SECRET
    raise RuntimeError("JWT_SECRET 환경변수가 없어요")


def issue_access_token(user_id: uuid.UUID, now: datetime | None = None) -> str:
    now = now or datetime.now(UTC)
    payload = {"sub": str(user_id), "typ": "access", "iat": now, "exp": now + ACCESS_TTL}
    return jwt.encode(payload, _secret(), algorithm=ALGORITHM)


def read_access_token(token: str) -> uuid.UUID:
    try:
        payload = jwt.decode(token, _secret(), algorithms=[ALGORITHM])
    except jwt.ExpiredSignatureError as e:
        raise unauthorized("로그인이 만료됐어요") from e
    except jwt.InvalidTokenError as e:
        raise unauthorized() from e
    if payload.get("typ") != "access":
        raise unauthorized()
    try:
        return uuid.UUID(payload["sub"])
    except (KeyError, ValueError) as e:
        raise unauthorized() from e


def _hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


async def issue_refresh_token(session: AsyncSession, user_id: uuid.UUID) -> str:
    token = secrets.token_urlsafe(48)
    session.add(
        RefreshToken(
            user_id=user_id,
            token_hash=_hash(token),
            expires_at=datetime.now(UTC) + REFRESH_TTL,
        )
    )
    await session.flush()
    return token


async def rotate_refresh_token(session: AsyncSession, token: str) -> tuple[uuid.UUID, str]:
    """refresh token을 확인하고 폐기한 뒤 새 것을 줘요. (user_id, 새 refresh token)"""
    row = (
        await session.execute(select(RefreshToken).where(RefreshToken.token_hash == _hash(token)))
    ).scalar_one_or_none()
    now = datetime.now(UTC)
    if row is None:
        raise unauthorized()
    if row.revoked_at is not None:
        # 오류로 끝나도 폐기는 남아야 하니 여기서 바로 저장해요.
        await revoke_all(session, row.user_id)
        await session.commit()
        raise unauthorized()
    if row.expires_at <= now:
        raise unauthorized("로그인이 만료됐어요")
    row.revoked_at = now
    return row.user_id, await issue_refresh_token(session, row.user_id)


async def revoke_all(session: AsyncSession, user_id: uuid.UUID) -> None:
    await session.execute(
        update(RefreshToken)
        .where(RefreshToken.user_id == user_id, RefreshToken.revoked_at.is_(None))
        .values(revoked_at=datetime.now(UTC))
    )
