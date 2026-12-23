"""Claude 호출. 구조화된 출력(Pydantic)으로 받고, 실패는 예외 대신 상태로 돌려줘요.

- 공식 SDK `anthropic`의 `messages.parse()`를 써요. 미리 채우기(prefill)는 쓰지 않아요.
- 요청 제한 시간 30초, SDK 재시도 1회, max_tokens 8,000, effort low (명세서 "3. AI 메뉴 고르기").
- 시스템 프롬프트(규칙 + 카탈로그)에 cache_control을 붙여 모든 사용자가 캐시를 같이 써요.
- stop_reason이 end_turn이 아니면 실패예요. 부르는 쪽이 규칙 식단으로 넘어가요.
- 키와 요청 원문은 로그에 남기지 않아요. 남기는 건 모델, 토큰 수, 걸린 시간, 상태뿐이에요.

테스트에서는 같은 `complete()`를 가진 FakeLLM으로 바꿔 끼워요.
"""

import logging
import time
from dataclasses import dataclass
from typing import Protocol, TypeVar

import anthropic
from pydantic import BaseModel, ValidationError

from app.config import get_settings

log = logging.getLogger(__name__)

T = TypeVar("T", bound=BaseModel)

TIMEOUT_S = 30.0
MAX_RETRIES = 1
MAX_TOKENS = 8000
EFFORT = "low"

# 상태 값 (llm_calls.status)
OK = "ok"
TIMEOUT = "timeout"
PARSE_ERROR = "parse_error"
CONNECTION_ERROR = "connection_error"
RATE_LIMITED = "rate_limited"
NO_CREDENTIALS = "no_credentials"


@dataclass
class LLMResult[T: BaseModel]:
    status: str
    model: str
    parsed: T | None = None
    input_tokens: int | None = None
    output_tokens: int | None = None
    cache_read_tokens: int | None = None
    cache_write_tokens: int | None = None
    latency_ms: int | None = None

    @property
    def ok(self) -> bool:
        return self.status == OK and self.parsed is not None


class LLMClient(Protocol):
    model: str

    async def complete(
        self, system: str, user: str | list[dict], schema: type[T], *, cache_system: bool = True
    ) -> LLMResult[T]: ...


class AnthropicLLM:
    def __init__(
        self,
        model: str | None = None,
        *,
        client: anthropic.AsyncAnthropic | None = None,
        effort: str = EFFORT,
        max_tokens: int = MAX_TOKENS,
    ) -> None:
        settings = get_settings()
        self.model = model or settings.llm_model
        self.effort = effort
        self.max_tokens = max_tokens
        if client is None:
            key = settings.anthropic_api_key
            # 키가 없으면 SDK가 환경변수나 `ant auth login` 로그인 정보를 찾아요.
            client = anthropic.AsyncAnthropic(
                api_key=key.get_secret_value() if key else None,
                timeout=TIMEOUT_S,
                max_retries=MAX_RETRIES,
            )
        self.client = client

    async def complete(
        self, system: str, user: str | list[dict], schema: type[T], *, cache_system: bool = True
    ) -> LLMResult[T]:
        block: dict = {"type": "text", "text": system}
        if cache_system:
            block["cache_control"] = {"type": "ephemeral"}
        started = time.perf_counter()
        result: LLMResult[T] = LLMResult(status=OK, model=self.model)
        try:
            response = await self.client.messages.parse(
                model=self.model,
                max_tokens=self.max_tokens,
                system=[block],
                messages=[{"role": "user", "content": user}],
                output_config={"effort": self.effort},
                output_format=schema,
            )
        except anthropic.APITimeoutError:
            result.status = TIMEOUT
        except anthropic.RateLimitError:
            result.status = RATE_LIMITED
        except anthropic.AuthenticationError:
            result.status = NO_CREDENTIALS
        except anthropic.APIStatusError as e:
            result.status = f"http_{e.status_code}"
            # API가 돌려준 오류 종류와 설명만 남겨요(요청 원문·개인정보는 넣지 않아요).
            err = e.body.get("error", {}) if isinstance(e.body, dict) else {}
            log.warning(
                "Claude API 오류 %s %s: %s",
                e.status_code,
                err.get("type", "-"),
                str(err.get("message", e.message))[:300],
            )
        except anthropic.APIConnectionError:
            result.status = CONNECTION_ERROR
        except (ValidationError, ValueError):
            result.status = PARSE_ERROR
        except TypeError as e:
            # 자격 증명이 하나도 없으면 SDK가 요청 전에 TypeError를 내요.
            if "api_key" in str(e) or "auth" in str(e).lower():
                result.status = NO_CREDENTIALS
            else:
                raise
        else:
            usage = response.usage
            result.input_tokens = usage.input_tokens
            result.output_tokens = usage.output_tokens
            result.cache_read_tokens = usage.cache_read_input_tokens or 0
            result.cache_write_tokens = usage.cache_creation_input_tokens or 0
            if response.stop_reason != "end_turn":
                result.status = str(response.stop_reason)
            elif response.parsed_output is None:
                result.status = PARSE_ERROR
            else:
                result.parsed = response.parsed_output
        result.latency_ms = round((time.perf_counter() - started) * 1000)
        return result
