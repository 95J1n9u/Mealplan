import asyncio
import contextlib
import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI

from app.api import (
    ads,
    auth,
    catalog,
    community,
    dev,
    health,
    legal,
    me,
    plans,
    premium,
    taste,
    video_notes,
    webhooks,
)
from app.api.errors import install_error_handlers
from app.auth.providers import AppleVerifier, KakaoVerifier
from app.config import get_settings
from app.db import SessionLocal, engine
from app.name_index import build_when_idle
from app.planner.catalog import load_catalog
from app.planner.llm import AnthropicLLM
from app.services.ads import AdmobKeys
from app.services.coach import AnthropicChat
from app.services.plans import PlanEnv
from app.services.revenuecat import RevenueCatRest
from app.videos.sync import run_forever
from app.videos.youtube import YouTubeApi


def _photo_llm_factory(llm):
    """PHOTO_LLM_MODEL이 있으면 사진 기록만 그 모델로 불러요."""
    model = get_settings().photo_llm_model.strip()
    if llm is None or not model:
        return None
    logging.getLogger(__name__).warning("사진 기록 모델: %s", model)
    return lambda: AnthropicLLM(model)


def _llm_factory():
    """ANTHROPIC_API_KEY가 있을 때만 AI를 써요. 없으면 규칙 식단만 만들어요."""
    settings = get_settings()
    key = settings.anthropic_api_key
    if key is None or not key.get_secret_value():
        logging.getLogger(__name__).warning("AI 식단 꺼짐: ANTHROPIC_API_KEY가 없어요")
        return None
    # 키 값은 남기지 않고 길이만 남겨요 (잘못 붙여 넣었는지 확인용)
    logging.getLogger(__name__).warning(
        "AI 식단 켜짐: 모델 %s, 키 길이 %d", settings.llm_model, len(key.get_secret_value())
    )
    return AnthropicLLM


def _youtube():
    """YOUTUBE_API_KEY가 있을 때만 요리 영상을 찾아요. 없으면 앱은 '준비 중'을 보여줘요."""
    key = get_settings().youtube_api_key
    if key is None or not key.get_secret_value():
        return None
    return YouTubeApi(key.get_secret_value())


async def _warm_catalog(delay_s: float = 10) -> None:
    """메뉴 카탈로그를 미리 읽어 둬요. 서버가 막 켜진 뒤 첫 식단을 만들 때 기다리지 않게요."""
    await asyncio.sleep(delay_s)
    try:
        async with SessionLocal() as session:
            await load_catalog(session)
    except Exception as e:  # noqa: BLE001 — 못 읽어도 식단을 만들 때 다시 읽어요
        logging.getLogger(__name__).warning("메뉴 미리 읽기 실패: %s", type(e).__name__)


@asynccontextmanager
async def _lifespan(app: FastAPI):
    settings = get_settings()
    tasks = [asyncio.create_task(_warm_catalog()), asyncio.create_task(build_when_idle(engine))]
    yt = app.state.youtube
    if yt is not None and settings.video_sync_enabled:
        logging.getLogger(__name__).warning(
            "요리 영상 자동 채우기 켜짐: 하루 검색 %d개", settings.video_daily_searches
        )
        tasks.append(
            asyncio.create_task(
                run_forever(
                    SessionLocal, yt, daily_searches=settings.video_daily_searches, every_s=3600
                )
            )
        )
    yield
    for task in tasks:
        task.cancel()
        with contextlib.suppress(asyncio.CancelledError):
            await task


def create_app() -> FastAPI:
    app = FastAPI(title="식단표 API", version="0.1.0", lifespan=_lifespan)
    install_error_handlers(app)

    # /health는 배포 확인용이라 /v1 밖에 둬요. 기능 API는 /v1 아래에 붙여요.
    app.include_router(health.router)
    app.include_router(legal.router)
    app.include_router(video_notes.router)
    for module in (auth, me, catalog, plans, taste, webhooks, ads, premium, community):
        app.include_router(module.router, prefix="/v1")
    if get_settings().app_env == "local":
        # 키 없이 앱 화면을 볼 수 있는 개발용 로그인 (운영에는 붙지 않음)
        app.include_router(dev.router, prefix="/v1")

    # 테스트에서 바꿔 끼우는 외부 연결
    llm = _llm_factory()
    app.state.plan_env = PlanEnv(
        session_factory=SessionLocal,
        llm_factory=llm,
        photo_llm_factory=_photo_llm_factory(llm),
        chat_factory=AnthropicChat if llm is not None else None,
    )
    app.state.verifiers = {"kakao": KakaoVerifier(), "apple": AppleVerifier()}
    app.state.revenuecat = RevenueCatRest()
    app.state.admob_keys = AdmobKeys()
    app.state.youtube = _youtube()
    return app


app = create_app()
