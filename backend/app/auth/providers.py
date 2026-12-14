"""카카오·Apple 토큰 확인. 확인되면 그 회사의 사용자 번호(provider_sub)를 돌려줘요.

- 카카오: 앱이 받은 access token으로 카카오 사용자 정보 API(/v2/user/me)를 불러 회원번호를 확인해요.
- Apple: identity token의 서명을 Apple 공개키(JWKS)로 확인하고,
  iss가 Apple, aud가 우리 번들 ID인지 봐요.

테스트에서는 같은 `verify()`를 가진 가짜로 바꿔 끼워요 (app.state.verifiers).
Apple authorization_code로 refresh token을 받아 두는 일(회원 탈퇴 때 토큰 해지용)은
Apple 키 정보가 준비되는 M6에서 붙여요.
"""

import asyncio
from typing import Protocol

import httpx
import jwt

from app.api.errors import unauthorized
from app.config import get_settings

KAKAO_ME_URL = "https://kapi.kakao.com/v2/user/me"
APPLE_ISSUER = "https://appleid.apple.com"
APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys"
TIMEOUT_S = 5.0


class Verifier(Protocol):
    async def verify(self, token: str) -> str: ...


class KakaoVerifier:
    async def verify(self, token: str) -> str:
        try:
            async with httpx.AsyncClient(timeout=TIMEOUT_S) as client:
                r = await client.get(KAKAO_ME_URL, headers={"Authorization": f"Bearer {token}"})
        except httpx.HTTPError as e:
            raise unauthorized("카카오에 연결하지 못했어요. 잠시 뒤 다시 해 주세요") from e
        if r.status_code != 200:
            raise unauthorized("카카오 로그인을 확인하지 못했어요")
        kakao_id = r.json().get("id")
        if kakao_id is None:
            raise unauthorized("카카오 로그인을 확인하지 못했어요")
        return str(kakao_id)


class AppleVerifier:
    def __init__(self) -> None:
        self._jwks = jwt.PyJWKClient(APPLE_JWKS_URL, cache_keys=True, timeout=int(TIMEOUT_S))

    async def verify(self, token: str) -> str:
        bundle_id = get_settings().apple_bundle_id
        if not bundle_id:
            raise unauthorized("Apple 로그인이 아직 설정되지 않았어요")
        try:
            key = await asyncio.to_thread(self._jwks.get_signing_key_from_jwt, token)
            claims = jwt.decode(
                token,
                key.key,
                algorithms=["RS256"],
                audience=bundle_id,
                issuer=APPLE_ISSUER,
            )
        except (jwt.InvalidTokenError, jwt.PyJWKClientError) as e:
            raise unauthorized("Apple 로그인을 확인하지 못했어요") from e
        return str(claims["sub"])
