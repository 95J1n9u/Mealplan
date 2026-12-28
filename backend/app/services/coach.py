"""AI 코치 든든이 (구독): 식단·먹은 기록·음식 영양을 묻고 답하는 대화.

꼭 지킬 규칙을 이렇게 지켜요 (2026-12-24 사용자 허용):
- 영양 숫자는 서버 도구가 DB(foods 계산 메뉴, 식약처 음식·가공식품)에서 꺼내 준 값만 말해요.
  Claude는 도구를 고르고 그 숫자를 옮기거나 더하기만 해요. 숫자를 만들지 말라고 프롬프트로 막아요.
- 개인정보를 보내지 않아요: 이름·몸무게·키·나이·성별·user_id는 프롬프트와 도구 결과에 없어요.
  하루 목표(열량·탄단지)와 목표 방향, 식단·기록 메뉴 이름만 보내요.
- 알레르기는 무엇인지 보내지 않고, 서버가 음식마다 "내 알레르기 재료가 있는지"만 참·거짓으로 붙여요.
- 대화는 서버에 저장하지 않아요. 앱이 최근 대화를 보내고,
  llm_calls에는 모델·토큰·시간·상태만 남겨요.
- 진단·처방·극단적 감량 조언은 하지 않고 전문가 상담을 권해요.
"""

import json
import logging
import time
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field
from datetime import date, timedelta
from typing import Any, Protocol

import anthropic
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.allergens import guess_allergens
from app.api.catalog import eaten_candidates
from app.config import get_settings
from app.models import Dish, DishIngredient, FoodAllergen, Plan, PlanMealItem, Profile
from app.models import PlanMeal as MealRow
from app.planner.llm import (
    CONNECTION_ERROR,
    NO_CREDENTIALS,
    OK,
    RATE_LIMITED,
    TIMEOUT,
)
from app.services import extras
from app.services import plans as svc
from app.services.usage import today_kst

log = logging.getLogger(__name__)

MAX_TOKENS = 2000
TIMEOUT_S = 40.0
# 도구를 부르고 답하는 왕복 최대 횟수 (넘으면 지금까지 쓴 글로 답해요)
MAX_ROUNDS = 5
# 앱이 보내는 최근 대화 (오래된 것부터 버려요)
MAX_TURNS = 12
MAX_TEXT = 1000
PLAN_DAYS_AHEAD = 3
FOOD_OPTIONS = 3

GOAL_LABELS = {
    "diet": "체지방 줄이기",
    "maintain": "지금 몸 유지하기",
    "muscle": "근육 늘리기",
    "bulk": "근육 늘리기",
}
STATE_LABELS = {
    "planned": "먹을 예정 (기록 전, 안 바꾸면 먹은 걸로 쳐요)",
    "locked": "먹을 예정 (고정)",
    "eaten": "먹음",
    "skipped": "안 먹음",
    "log": "먹고 기록하는 끼니",
}
GROUP_LABELS = {"home": "집밥 메뉴", "dish": "식당·배달 음식", "processed": "가공식품·편의점"}
# 앱 말풍선 아래에 "식단 참고"처럼 보여 줄 이름
TOOL_LABELS = {
    "get_today": "오늘 식단과 기록 참고",
    "get_plan_days": "3일 식단 참고",
    "find_food": "음식 영양 찾기",
}

SYSTEM = """너는 식단 앱 '잇츠플랜'의 코치 '든든이'야.
건강한 식단을 다양하게 즐기도록 돕는 다정한 코치야.

지킬 것:
- 칼로리·그램·단백질·탄수화물·지방 같은 숫자는 도구가 준 값만 써.
  그대로 옮기거나 더하고 빼는 것만 돼.
  도구에 없는 숫자는 절대 만들지 마. 양을 말할 땐 '1인분', '반 공기', '한 개'처럼 말로 해.
- 사용자의 오늘 식단·먹은 기록·남은 양을 묻거나 '분석해줘'라고 하면 get_today를 먼저 불러.
  앞으로의 식단을 물으면 get_plan_days를 불러.
- 특정 음식의 영양을 묻거나 음식을 권할 땐 find_food로 확인해. 못 찾으면 모른다고 해.
- has_my_allergen이 true인 음식은 절대 권하지 마. 알레르기가 무엇인지는 너도 몰라.
- 음식을 권할 땐 식단표에 있는 메뉴나 find_food로 확인한 음식 위주로 권해.
- 너는 의사·영양사가 아니야. 병·약·임신·수유·섭식 문제·심한 증상은 진단하거나 처방하지 말고
  전문가와 상담하라고 짧게 말해.
- 굶기, 끼니 거르기, 하루 열량을 크게 줄이기 같은 극단적인 조언은 하지 마.
- 식단대로 못 먹어도 꾸짖지 마. 괜찮다고 하고 다음 끼니에서 맞추는 방법을 알려 줘.
- 식단·음식·식습관과 관계없는 질문은 한 문장으로 정중히 거절하고 식단 이야기로 돌려.
- 앱 기능: 메뉴를 바꾸려면 끼니 카드의 '바꾸기', 다르게 먹었으면 '다르게 먹었어요',
  밖에서 먹었으면 '밖에서 먹었어요', 식단에 없는 간식·야식은 식단표 맨 아래 '음식 더하기',
  다음 식단은 마지막 날 카드의 '다음 3일 식단 바로 만들기'.

답하는 방식:
- 한국어 해요체로, 3~6문장 안으로 짧게. 꼭 필요할 때만 짧은 목록(- )을 써.
- 강조는 **굵게**만 써. 표, 제목(#), 링크는 쓰지 마. 이모지는 많아야 하나."""

TOOLS: list[dict[str, Any]] = [
    {
        "name": "get_today",
        "description": (
            "오늘 하루 목표(열량·탄단지), 목표 방향, 오늘 끼니별 메뉴·상태·영양, "
            "먹은 합계와 목표까지 남은 양을 돌려줘요. 숫자는 모두 DB 값이에요."
        ),
        "input_schema": {"type": "object", "properties": {}},
    },
    {
        "name": "get_plan_days",
        "description": "오늘부터 3일 동안의 식단(끼니별 메뉴 이름과 하루 합계)을 돌려줘요.",
        "input_schema": {"type": "object", "properties": {}},
    },
    {
        "name": "find_food",
        "description": (
            "음식 이름으로 DB에서 1인분 영양을 찾아요 (집밥 메뉴, 식당·배달 음식, 가공식품). "
            "has_my_allergen이 true면 사용자의 알레르기 재료가 들어 있어요."
        ),
        "input_schema": {
            "type": "object",
            "properties": {"name": {"type": "string", "description": "음식 이름 (예: 김치찌개)"}},
            "required": ["name"],
        },
    },
]


@dataclass
class ChatResult:
    status: str
    model: str
    text: str = ""
    tools_used: list[str] = field(default_factory=list)
    input_tokens: int | None = None
    output_tokens: int | None = None
    cache_read_tokens: int | None = None
    latency_ms: int | None = None

    @property
    def ok(self) -> bool:
        return self.status == OK and bool(self.text.strip())


ToolRunner = Callable[[str, dict[str, Any]], Awaitable[dict[str, Any]]]


class ChatLLM(Protocol):
    model: str

    async def chat(
        self, system: str, messages: list[dict], tools: list[dict], run_tool: ToolRunner
    ) -> ChatResult: ...


class AnthropicChat:
    """도구를 쓰는 대화 (공식 SDK messages.create, 도구 반복은 직접 돌려요)."""

    def __init__(self, model: str | None = None, *, client=None) -> None:
        settings = get_settings()
        self.model = model or settings.llm_model
        if client is None:
            key = settings.anthropic_api_key
            client = anthropic.AsyncAnthropic(
                api_key=key.get_secret_value() if key else None,
                timeout=TIMEOUT_S,
                max_retries=1,
            )
        self.client = client

    async def chat(
        self, system: str, messages: list[dict], tools: list[dict], run_tool: ToolRunner
    ) -> ChatResult:
        result = ChatResult(status=OK, model=self.model, input_tokens=0, output_tokens=0)
        result.cache_read_tokens = 0
        started = time.perf_counter()
        msgs = list(messages)
        texts: list[str] = []
        try:
            for _ in range(MAX_ROUNDS):
                response = await self.client.messages.create(
                    model=self.model,
                    max_tokens=MAX_TOKENS,
                    system=[
                        {"type": "text", "text": system, "cache_control": {"type": "ephemeral"}}
                    ],
                    tools=tools,
                    messages=msgs,
                    output_config={"effort": "low"},
                )
                u = response.usage
                result.input_tokens += u.input_tokens
                result.output_tokens += u.output_tokens
                result.cache_read_tokens += u.cache_read_input_tokens or 0
                texts = [b.text for b in response.content if b.type == "text"]
                if response.stop_reason != "tool_use":
                    if response.stop_reason not in ("end_turn", "max_tokens"):
                        result.status = str(response.stop_reason)
                    break
                msgs.append({"role": "assistant", "content": response.content})
                outputs = []
                for b in response.content:
                    if b.type != "tool_use":
                        continue
                    result.tools_used.append(b.name)
                    out = await run_tool(b.name, dict(b.input or {}))
                    outputs.append(
                        {
                            "type": "tool_result",
                            "tool_use_id": b.id,
                            "content": json.dumps(out, ensure_ascii=False),
                        }
                    )
                msgs.append({"role": "user", "content": outputs})
        except anthropic.APITimeoutError:
            result.status = TIMEOUT
        except anthropic.RateLimitError:
            result.status = RATE_LIMITED
        except anthropic.AuthenticationError:
            result.status = NO_CREDENTIALS
        except anthropic.APIStatusError as e:
            result.status = f"http_{e.status_code}"
            log.warning("코치 Claude API 오류 %s", e.status_code)
        except anthropic.APIConnectionError:
            result.status = CONNECTION_ERROR
        result.text = "\n".join(t.strip() for t in texts if t.strip())
        result.latency_ms = round((time.perf_counter() - started) * 1000)
        return result


# ── 도구 (DB에서 꺼내요. 개인정보 없이) ─────────────────────────────


def _m(kcal: float, p: float, c: float, f: float) -> dict[str, float]:
    return {
        "kcal": round(kcal),
        "protein_g": round(p, 1),
        "carb_g": round(c, 1),
        "fat_g": round(f, 1),
    }


async def _days(session: AsyncSession, user_id, start: date, end: date) -> dict[date, tuple]:
    """날짜마다 그날을 덮는 가장 최근 식단과 끼니들."""
    rows = await session.execute(
        select(MealRow, Plan)
        .join(Plan, Plan.id == MealRow.plan_id)
        .where(
            Plan.user_id == user_id,
            Plan.status == "ready",
            Plan.deleted_at.is_(None),
            MealRow.date >= start,
            MealRow.date <= end,
        )
        .order_by(Plan.created_at, MealRow.slot_index)
    )
    by_day: dict[date, tuple] = {}
    for meal, plan in rows:
        prev = by_day.get(meal.date)
        if prev is None or prev[0].id != plan.id:
            by_day[meal.date] = (plan, [])  # 나중에 만든 식단이 덮어써요 (만든 순으로 읽어서)
        by_day[meal.date][1].append(meal)
    return by_day


async def _items(session: AsyncSession, meal_ids: list[int]) -> dict[int, list[dict]]:
    if not meal_ids:
        return {}
    rows = await session.execute(
        select(PlanMealItem, Dish.name_ko)
        .outerjoin(Dish, Dish.id == PlanMealItem.dish_id)
        .where(PlanMealItem.plan_meal_id.in_(meal_ids))
        .order_by(PlanMealItem.id)
    )
    out: dict[int, list[dict]] = {}
    for item, dish_name in rows:
        out.setdefault(item.plan_meal_id, []).append(
            {
                "name": dish_name or item.custom_name or "",
                "portion": round(item.portion, 2),
                **_m(item.kcal, item.protein_g, item.carb_g, item.fat_g),
            }
        )
    return out


def _totals(items: list[dict]) -> dict[str, float]:
    return _m(*(sum(i[k] for i in items) for k in ("kcal", "protein_g", "carb_g", "fat_g")))


async def tool_today(session: AsyncSession, user_id, profile: Profile) -> dict[str, Any]:
    today = today_kst()
    days = await _days(session, user_id, today, today)
    goal = GOAL_LABELS.get(profile.goal_type or "", "")
    if today not in days:
        return {
            "date": today.isoformat(),
            "goal": goal,
            "target": _m(profile.kcal, profile.protein_g, profile.carb_g, profile.fat_g),
            "meals": [],
            "note": "오늘 식단이 없어요. 식단표에서 새 식단을 만들 수 있어요.",
        }
    plan, meals = days[today]
    t = svc.day_targets(svc.prefs_of(plan), today)
    items = await _items(session, [m.id for m in meals])
    out_meals = []
    eaten = [0.0, 0.0, 0.0, 0.0]
    for m in meals:
        its = items.get(m.id, [])
        out_meals.append(
            {
                "label": m.slot_label,
                "state": STATE_LABELS.get(m.state, m.state),
                "items": its,
                "total": _totals(its),
            }
        )
        if m.state == "eaten" or (m.state == "log" and its):
            for i, k in enumerate(("kcal", "protein_g", "carb_g", "fat_g")):
                eaten[i] += sum(x[k] for x in its)
    more = [
        {"name": name, "portion": round(e.portion, 2), **_m(e.kcal, e.protein_g, e.carb_g, e.fat_g)}
        for e, name in (await extras.extras_between(session, user_id, today, today)).get(today, [])
    ]
    for i, k in enumerate(("kcal", "protein_g", "carb_g", "fat_g")):
        eaten[i] += sum(x[k] for x in more)
    target = (t.kcal, t.protein, t.carb, t.fat)
    return {
        "date": today.isoformat(),
        "goal": goal,
        "target": _m(*target),
        "meals": out_meals,
        "extra_foods": more,
        "recorded_eaten": _m(*eaten),
        "left_to_target": _m(*(max(0.0, a - b) for a, b in zip(target, eaten, strict=True))),
        "note": "recorded_eaten은 '먹음'으로 기록한 끼니와 extra_foods(식단에 없는 음식)를 "
        "더한 값이에요.",
    }


async def tool_plan_days(session: AsyncSession, user_id) -> dict[str, Any]:
    today = today_kst()
    days = await _days(session, user_id, today, today + timedelta(days=PLAN_DAYS_AHEAD - 1))
    meal_ids = [m.id for _, meals in days.values() for m in meals]
    items = await _items(session, meal_ids)
    out = []
    for d, (_, meals) in sorted(days.items()):
        all_items = [i for m in meals for i in items.get(m.id, [])]
        out.append(
            {
                "date": d.isoformat(),
                "meals": [
                    {
                        "label": m.slot_label,
                        "state": STATE_LABELS.get(m.state, m.state),
                        "menus": [i["name"] for i in items.get(m.id, [])],
                    }
                    for m in meals
                ],
                "day_total": _totals(all_items),
            }
        )
    if not out:
        return {"days": [], "note": "앞으로의 식단이 없어요."}
    return {"days": out}


async def tool_find_food(session: AsyncSession, profile: Profile, name: str) -> dict[str, Any]:
    name = name.strip()[:30]
    if not name:
        return {"foods": [], "note": "음식 이름이 비었어요."}
    found = await eaten_candidates(session, name, FOOD_OPTIONS)
    mine = set(profile.allergen_codes or [])
    dish_ids = [o.dish_id for o in found if o.dish_id is not None]
    dish_codes: dict[int, set[str]] = {}
    if dish_ids and mine:
        rows = await session.execute(
            select(DishIngredient.dish_id, FoodAllergen.allergen_code)
            .join(FoodAllergen, FoodAllergen.food_id == DishIngredient.food_id)
            .where(DishIngredient.dish_id.in_(dish_ids))
        )
        for dish_id, code in rows:
            dish_codes.setdefault(dish_id, set()).add(code)
    foods = []
    for o in found:
        codes = dish_codes.get(o.dish_id, set()) if o.dish_id else guess_allergens(o.name)
        n = o.per_serving
        foods.append(
            {
                "name": o.name if o.maker is None else f"{o.name} ({o.maker})",
                "kind": GROUP_LABELS.get(o.group, o.group),
                "per_serving": _m(n.kcal, n.protein_g, n.carb_g, n.fat_g),
                "serving_g": round(o.serving_g) if o.serving_g else None,
                "has_my_allergen": bool(codes & mine),
            }
        )
    if not foods:
        return {"foods": [], "note": f"'{name}'을(를) DB에서 못 찾았어요. 숫자를 말하지 마세요."}
    return {"foods": foods}


def clean_turns(turns: list[tuple[str, str]]) -> list[dict]:
    """앱이 보낸 대화를 API 모양으로. 최근 것만, 글자 수를 자르고, 사용자 말로 시작·끝나게."""
    msgs: list[dict] = []
    for role, text in turns[-MAX_TURNS:]:
        text = text.strip()[:MAX_TEXT]
        if not text or role not in ("user", "assistant"):
            continue
        if msgs and msgs[-1]["role"] == role:
            msgs[-1]["content"] += "\n" + text
        else:
            msgs.append({"role": role, "content": text})
    while msgs and msgs[0]["role"] != "user":
        msgs.pop(0)
    return msgs


async def reply(
    llm: ChatLLM, session: AsyncSession, user_id, profile: Profile, turns: list[tuple[str, str]]
) -> ChatResult:
    async def run_tool(name: str, args: dict[str, Any]) -> dict[str, Any]:
        if name == "get_today":
            return await tool_today(session, user_id, profile)
        if name == "get_plan_days":
            return await tool_plan_days(session, user_id)
        if name == "find_food":
            return await tool_find_food(session, profile, str(args.get("name", "")))
        return {"error": "모르는 도구예요"}

    return await llm.chat(SYSTEM, clean_turns(turns), TOOLS, run_tool)
