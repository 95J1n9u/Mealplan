from fastapi import FastAPI

from app.api import auth, catalog, dev, health, me, plans, webhooks
from app.api.errors import install_error_handlers
from app.auth.providers import AppleVerifier, KakaoVerifier
from app.config import get_settings
from app.db import SessionLocal
from app.planner.llm import AnthropicLLM
from app.services.plans import PlanEnv
from app.services.revenuecat import RevenueCatRest


def _llm_factory():
    """ANTHROPIC_API_KEY가 있을 때만 AI를 써요. 없으면 규칙 식단만 만들어요."""
    key = get_settings().anthropic_api_key
    if key is None or not key.get_secret_value():
        return None
    return AnthropicLLM


def create_app() -> FastAPI:
    app = FastAPI(title="식단표 API", version="0.1.0")
    install_error_handlers(app)

    # /health는 배포 확인용이라 /v1 밖에 둬요. 기능 API는 /v1 아래에 붙여요.
    app.include_router(health.router)
    for module in (auth, me, catalog, plans, webhooks):
        app.include_router(module.router, prefix="/v1")
    if get_settings().app_env == "local":
        # 키 없이 앱 화면을 볼 수 있는 개발용 로그인 (운영에는 붙지 않음)
        app.include_router(dev.router, prefix="/v1")

    # 테스트에서 바꿔 끼우는 외부 연결
    app.state.plan_env = PlanEnv(session_factory=SessionLocal, llm_factory=_llm_factory())
    app.state.verifiers = {"kakao": KakaoVerifier(), "apple": AppleVerifier()}
    app.state.revenuecat = RevenueCatRest()
    return app


app = create_app()
