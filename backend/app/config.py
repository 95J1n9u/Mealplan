"""환경변수 설정. 비밀값은 환경변수(.env 또는 Railway 변수)로만 받아요."""

from functools import lru_cache

from pydantic import SecretStr, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

# 호스팅(Render, Railway)이 주는 DB 주소는 드라이버가 없는 postgres:// 나 postgresql:// 라서
# 우리 비동기 드라이버(asyncpg) 주소로 바꿔요.
_PLAIN_PG_PREFIXES = ("postgres://", "postgresql://")


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_env: str = "local"
    database_url: str = "postgresql+asyncpg://mealplan:mealplan@localhost:5432/mealplan"

    llm_model: str = "claude-haiku-5-5"
    # 사진 기록만 다른 모델로 (비우면 llm_model). 한국 반찬 알아보기는 큰 모델이 훨씬 정확해요
    photo_llm_model: str = ""
    anthropic_api_key: SecretStr | None = None

    # 로그인과 결제
    jwt_secret: SecretStr | None = None
    kakao_rest_api_key: SecretStr | None = None
    kakao_app_id: str = ""  # 카카오 앱 ID(숫자, 비밀값 아님). 이 앱에서 받은 토큰만 받아요
    apple_bundle_id: str = ""
    revenuecat_secret_key: SecretStr | None = None
    # 점검용 카카오 회원번호(쉼표로 여러 개). 로그인하면 결제 없이 프리미엄, 제한·광고 없음.
    # 개인 계정 번호라 저장소에 적지 않고 Render 환경변수에만 둬요.
    tester_kakao_ids: str = ""
    # 운영자 카카오 회원번호(쉼표로 여러 개). 이야기(게시판)의 신고를 보고 글을 숨길 수 있어요.
    # 개인 계정 번호라 저장소에 적지 않고 Render 환경변수에만 둬요.
    admin_kakao_ids: str = ""
    # 이야기(게시판·동네 맛집)를 열어 둘지. 문제가 생기면 false로 바로 닫아요.
    community_enabled: bool = True
    revenuecat_webhook_auth: SecretStr | None = None
    # 무료 식단을 만들 때 보상형 광고 시청(AdMob 서버 측 확인)을 요구할지.
    # AdMob 콘솔에 SSV 주소를 넣은 뒤에 켜요. 꺼져 있으면 광고 없이 만들어요.
    ad_reward_required: bool = False

    # 메뉴 요리 영상(유튜브 Data API v3). 키가 있으면 서버가 매일 영상이 없는 메뉴를 찾아 붙여요.
    # 하루 할당량 10,000단위 중 검색 1번이 100단위라 하루 검색 수를 90으로 둬요 (나머지는 점검용).
    youtube_api_key: SecretStr | None = None
    video_sync_enabled: bool = True
    video_daily_searches: int = 90

    # 약관·개인정보처리방침(/legal/...)에 넣는 운영자 이름과 문의처.
    # 저장소에 두지 않고 환경변수로 넣어요.
    legal_operator: str = "잇츠플랜 운영자"
    legal_contact: str = "앱 설정의 문의하기"
    legal_effective_date: str = "2027년 1월 1일"

    # 가져오기 스크립트 전용 (backend/scripts/). 앱 서버는 쓰지 않아요.
    mfds_api_key: SecretStr | None = None  # 식품안전나라 Open API (조리식품 레시피 COOKRCP01)
    data_go_kr_api_key: SecretStr | None = None  # 공공데이터포털 (식품영양성분)
    mafra_api_key: SecretStr | None = None  # 농식품 공공데이터포털 (레시피 기본정보·재료정보)

    @field_validator("database_url")
    @classmethod
    def _use_asyncpg(cls, url: str) -> str:
        for prefix in _PLAIN_PG_PREFIXES:
            if url.startswith(prefix):
                return "postgresql+asyncpg://" + url[len(prefix) :]
        return url


@lru_cache
def get_settings() -> Settings:
    return Settings()
