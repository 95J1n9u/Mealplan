"""카카오 토큰 확인: 우리 앱(KAKAO_APP_ID)에서 받은 토큰만 받아요."""

import pytest

from app.api.errors import ApiError
from app.auth.providers import KakaoVerifier, kakao_user_id


def test_kakao_token_from_our_app_gives_user_id():
    assert kakao_user_id({"id": 12345, "app_id": 777, "expires_in": 100}, "777") == "12345"


@pytest.mark.parametrize(
    "info",
    [
        {"id": 12345, "app_id": 999},  # 다른 앱에서 받은 토큰
        {"id": 12345},  # 앱 정보 없음
        {"app_id": 777},  # 회원번호 없음
    ],
)
def test_kakao_token_rejected(info):
    with pytest.raises(ApiError):
        kakao_user_id(info, "777")


async def test_kakao_without_app_id_setting_is_rejected(monkeypatch):
    monkeypatch.setenv("KAKAO_APP_ID", "")
    from app.config import get_settings

    get_settings.cache_clear()
    try:
        with pytest.raises(ApiError):
            await KakaoVerifier().verify("token")
    finally:
        get_settings.cache_clear()
