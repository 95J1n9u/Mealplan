"""AI 호출 기록 (llm_calls). 모델, 토큰 수, 캐시 적중 토큰, 걸린 시간, 상태만 남겨요.

요청 원문, 응답 원문, 개인정보, 건강 관련 값은 남기지 않아요.
"""

import uuid

from sqlalchemy.ext.asyncio import AsyncSession

from app.models import LlmCall
from app.planner.llm import LLMResult


async def save_llm_call(
    session: AsyncSession, call: LLMResult, plan_id: uuid.UUID | None = None
) -> LlmCall:
    row = LlmCall(
        plan_id=plan_id,
        model=call.model,
        input_tokens=call.input_tokens,
        output_tokens=call.output_tokens,
        cache_read_tokens=call.cache_read_tokens,
        latency_ms=call.latency_ms,
        status=call.status[:32],
    )
    session.add(row)
    await session.flush()
    return row
