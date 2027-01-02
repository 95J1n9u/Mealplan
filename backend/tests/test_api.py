"""API 통합 테스트: httpx로 실제 PostgreSQL에 붙어 로그인 → 목표 → 식단 → 고치기 → 바꾸기 → 장보기.

외부 연결(카카오·Apple·RevenueCat·Claude)은 가짜로 바꾸고, 테스트용 작은 메뉴 카탈로그를 써요.
모든 변경은 테스트가 끝나면 되돌려요 (conftest.db_session).
"""

import json
import uuid
from contextlib import asynccontextmanager
from datetime import UTC, datetime, timedelta

import httpx
import pytest
from sqlalchemy import delete, func, select, text, update

from app.db import get_session
from app.main import create_app
from app.models import Dish as DishRow
from app.models import (
    DishIngredient,
    Food,
    FoodAllergen,
    LlmCall,
    Plan,
    ShoppingItem,
    Subscription,
    UsageCounter,
)
from app.models import PlanMeal as MealRow
from app.planner import llm as llm_mod
from app.planner.catalog import load_dishes
from app.planner.llm import LLMResult
from app.planner.llm_prompt import DayPick, MealPick, WeekPick
from app.services.plans import PlanEnv
from app.services.revenuecat import EntitlementState
from app.services.usage import today_kst

WEBHOOK_SECRET = "test-webhook-secret"

# (이름, 역할, kcal, 단백질, 탄수화물, 지방, 재료[(재료 키, g)], 태그)
DISHES = [
    ("테스트 흰밥", "staple", 300, 5, 66, 1, [("rice", 90)], []),
    ("테스트 현미밥", "staple", 320, 7, 68, 2, [("rice", 95)], []),
    ("테스트 잡곡밥", "staple", 290, 6, 62, 2, [("rice", 85)], []),
    ("테스트 보리밥", "staple", 310, 6, 67, 1, [("rice", 92)], []),
    ("테스트 흑미밥", "staple", 305, 6, 65, 2, [("rice", 90)], []),
    ("테스트 콩밥", "staple", 330, 9, 64, 3, [("rice", 85), ("tofu", 20)], []),
    ("테스트 제육볶음", "main", 380, 30, 14, 22, [("pork", 120), ("soy", 10)], []),
    ("테스트 두부조림", "main", 220, 18, 10, 12, [("tofu", 150), ("soy", 10)], []),
    ("테스트 계란말이", "main", 240, 16, 4, 17, [("egg", 120)], []),
    ("테스트 닭가슴살구이", "main", 260, 40, 3, 9, [("chicken", 150)], []),
    ("테스트 돼지수육", "main", 330, 28, 2, 23, [("pork", 110)], []),
    ("테스트 두부스테이크", "main", 280, 24, 12, 15, [("tofu", 180)], []),
    ("테스트 시금치나물", "side", 70, 4, 7, 3, [("spinach", 80), ("soy", 5)], []),
    ("테스트 콩나물무침", "side", 55, 4, 6, 2, [("spinach", 60)], []),
    ("테스트 두부부침", "side", 140, 10, 4, 9, [("tofu", 90)], []),
    ("테스트 계란찜", "side", 110, 9, 2, 7, [("egg", 80)], []),
    ("테스트 무생채", "side", 45, 1, 9, 1, [("spinach", 50)], []),
    ("테스트 닭가슴살샐러드", "side", 150, 22, 6, 4, [("chicken", 90), ("spinach", 40)], []),
    ("테스트 된장국", "soup", 90, 7, 8, 3, [("tofu", 50), ("soy", 8)], []),
    ("테스트 시금치국", "soup", 70, 5, 6, 3, [("spinach", 60)], []),
    ("테스트 돼지고기김치찌개", "soup", 180, 14, 8, 10, [("pork", 60)], []),
    ("테스트 제육덮밥", "one_dish", 650, 32, 85, 20, [("rice", 100), ("pork", 120)], []),
    ("테스트 닭가슴살비빔밥", "one_dish", 560, 38, 80, 10, [("rice", 100), ("chicken", 110)], []),
    ("테스트 두부덮밥", "one_dish", 520, 24, 82, 11, [("rice", 100), ("tofu", 150)], []),
    ("테스트 돼지국밥", "one_dish", 600, 30, 70, 18, [("rice", 100), ("pork", 90)], []),
    ("테스트 닭죽", "one_dish", 450, 28, 65, 7, [("rice", 70), ("chicken", 80)], []),
]
FOODS = {
    "rice": ("테스트쌀_백미", "grain", False, None),
    "pork": ("테스트돼지고기_앞다리", "meat", False, None),
    "tofu": ("테스트두부", "dairy_egg", False, "soybean"),
    "egg": ("테스트달걀", "dairy_egg", False, "egg"),
    "chicken": ("테스트닭고기_가슴살", "meat", False, "chicken"),
    "spinach": ("테스트시금치", "veg", False, None),
    "soy": ("테스트간장", "sauce", True, "soybean"),
}
AISLES = [
    ("veg", "채소·과일", 1),
    ("meat", "정육·계란", 2),
    ("seafood", "수산", 3),
    ("dairy_egg", "두부·유제품", 4),
    ("grain", "곡물·면", 5),
    ("sauce", "양념·소스", 6),
    ("frozen", "냉동", 7),
    ("etc", "기타", 8),
]


@pytest.fixture
async def catalog(db_session):
    """테스트 메뉴를 DB에 넣고 id 목록을 돌려줘요."""
    for code, name, sort in AISLES:
        await db_session.execute(
            text(
                "INSERT INTO aisles(code, name_ko, sort) VALUES (:c, :n, :s) "
                "ON CONFLICT (code) DO NOTHING"
            ),
            {"c": code, "n": name, "s": sort},
        )
    food_ids = {}
    for key, (name, aisle, pantry, allergen) in FOODS.items():
        f = Food(name_ko=name, aisle_code=aisle, is_pantry=pantry, source="own")
        db_session.add(f)
        await db_session.flush()
        food_ids[key] = f.id
        if allergen:
            db_session.add(FoodAllergen(food_id=f.id, allergen_code=allergen))
    dish_ids = []
    for n, (name, role, kcal, p, c, f, ings, tags) in enumerate(DISHES):
        d = DishRow(
            name_ko=name,
            slot_role=role,
            cuisine="korean",
            serving_g=sum(g for _, g in ings),
            kcal=kcal,
            protein_g=p,
            carb_g=c,
            fat_g=f,
            portion_min=0.5,
            portion_max=1.5,
            tags=tags,
            status="reviewed",
            source="own",
            source_ref=f"api-test-{n}",
        )
        db_session.add(d)
        await db_session.flush()
        dish_ids.append(d.id)
        for key, grams in ings:
            db_session.add(
                DishIngredient(dish_id=d.id, food_id=food_ids[key], grams_per_serving=grams)
            )
    await db_session.flush()
    by_name = {row[0]: i for row, i in zip(DISHES, dish_ids, strict=True)}
    return {"dish_ids": dish_ids, "food_ids": food_ids, "by_name": by_name}


class FakeVerifier:
    def __init__(self, prefix: str) -> None:
        self.prefix = prefix

    async def verify(self, token: str) -> str:
        if token == "bad":
            from app.api.errors import unauthorized

            raise unauthorized("확인하지 못했어요")
        return f"{self.prefix}-{token}"


class FakeRevenueCat:
    def __init__(self) -> None:
        self.state: EntitlementState | None = None

    async def fetch(self, app_user_id: str):
        return self.state


class RolePickLLM:
    """사용자 메시지의 날짜·끼니에 맞춰 테스트 카탈로그에서 끼니 틀대로 골라 주는 가짜 AI."""

    model = "fake-llm"

    def __init__(self, dishes) -> None:
        self.by_role = {}
        for d in dishes:
            self.by_role.setdefault(d.slot_role, []).append(d.id)

    async def complete(self, system, user, schema, *, cache_system=True):
        req = json.loads(user)
        banned = set(req["banned_dish_ids"])
        pools = {r: [i for i in ids if i not in banned] for r, ids in self.by_role.items()}
        days = []
        n = 0
        for d in req["dates"]:
            meals = []
            for s in req["slots"]:
                k = n // 2
                if n % 2 == 0:  # 밥 + 주반찬 + 곁반찬
                    pick = [pools[r][k % len(pools[r])] for r in ("staple", "main", "side")]
                else:  # 한 그릇 요리
                    pick = [pools["one_dish"][k % len(pools["one_dish"])]]
                meals.append(MealPick(slot_index=s["slot_index"], dish_ids=pick))
                n += 1
            days.append(DayPick(date=d, meals=meals))
        return LLMResult(
            status=llm_mod.OK,
            model=self.model,
            parsed=WeekPick(days=days),
            input_tokens=10,
            output_tokens=5,
            cache_read_tokens=8,
            latency_ms=1,
        )


class Api:
    def __init__(self, client, env, rc) -> None:
        self.c = client
        self.env = env
        self.rc = rc
        self.pending = []

    async def run_pending(self) -> None:
        while self.pending:
            await self.pending.pop(0)

    async def login(self, token: str = "u1") -> dict:
        r = await self.c.post("/v1/auth/kakao", json={"access_token": token})
        assert r.status_code == 200, r.text
        body = r.json()
        self.c.headers["Authorization"] = f"Bearer {body['access_token']}"
        return body

    async def setup_profile(self, **overrides) -> None:
        for kind in ("terms", "privacy", "sensitive"):
            r = await self.c.post(
                "/v1/me/consents", json={"type": kind, "version": "1", "agreed": True}
            )
            assert r.status_code == 204
        profile = {
            "kcal": 1800,
            "protein_g": 110,
            "carb_g": 200,
            "fat_g": 55,
            "meals_per_day": 2,
            "household_size": 2,
            "allergen_codes": ["egg"],
        }
        profile.update(overrides)
        r = await self.c.put("/v1/me/profile", json=profile)
        assert r.status_code == 200, r.text

    async def make_plan(self, period="week") -> dict:
        start = today_kst().isoformat()
        r = await self.c.post("/v1/plans", json={"period": period, "start_date": start})
        assert r.status_code == 202, r.text
        await self.run_pending()
        r = await self.c.get(f"/v1/plans/{r.json()['plan_id']}")
        assert r.status_code == 200
        return r.json()


@pytest.fixture
async def api(db_session, catalog, monkeypatch):
    from pydantic import SecretStr

    from app.config import get_settings

    monkeypatch.setattr(get_settings(), "revenuecat_webhook_auth", SecretStr(WEBHOOK_SECRET))
    app = create_app()

    async def same_session():
        yield db_session

    @asynccontextmanager
    async def session_factory():
        yield db_session

    async def test_catalog(session):
        return list((await load_dishes(session, catalog["dish_ids"])).values())

    holder = {}
    env = PlanEnv(
        session_factory=session_factory,
        catalog_loader=test_catalog,
        llm_factory=None,
        spawn=lambda coro: holder["api"].pending.append(coro),
    )
    rc = FakeRevenueCat()
    app.dependency_overrides[get_session] = same_session
    app.state.plan_env = env
    app.state.verifiers = {"kakao": FakeVerifier("kakao"), "apple": FakeVerifier("apple")}
    app.state.revenuecat = rc
    async with httpx.AsyncClient(
        transport=httpx.ASGITransport(app=app), base_url="http://test"
    ) as client:
        holder["api"] = Api(client, env, rc)
        yield holder["api"]


def all_items(plan):
    return [i for d in plan["days"] for m in d["meals"] for i in m["items"]]


# ── 로그인 ──────────────────────────────────────────────────────────


async def test_login_new_then_existing_user(api):
    first = await api.login("same")
    again = await api.login("same")
    assert first["user"]["is_new"] is True
    assert again["user"]["is_new"] is False
    assert first["user"]["id"] == again["user"]["id"]
    r = await api.c.post("/v1/auth/kakao", json={"access_token": "bad"})
    assert r.status_code == 401
    assert r.json()["error"]["code"] == "unauthorized"


async def test_refresh_rotates_and_reuse_revokes_everything(api):
    body = await api.login()
    old = body["refresh_token"]
    r = await api.c.post("/v1/auth/refresh", json={"refresh_token": old})
    assert r.status_code == 200
    new = r.json()["refresh_token"]
    assert new != old
    # 이미 쓴 refresh token이 다시 오면 도난으로 보고 모두 폐기해요.
    r = await api.c.post("/v1/auth/refresh", json={"refresh_token": old})
    assert r.status_code == 401
    r = await api.c.post("/v1/auth/refresh", json={"refresh_token": new})
    assert r.status_code == 401


async def test_requires_login_and_error_shape(api):
    r = await api.c.get("/v1/plans")
    assert r.status_code == 401
    assert r.json() == {"error": {"code": "unauthorized", "message": "다시 로그인해 주세요"}}
    api.c.headers["Authorization"] = "Bearer not-a-jwt"
    assert (await api.c.get("/v1/plans")).status_code == 401


# ── 프로필과 동의 ────────────────────────────────────────────────────


async def test_profile_needs_consent_and_safe_target(api, catalog):
    await api.login()
    assert (await api.c.get("/v1/me/profile")).status_code == 404
    profile = {"kcal": 2000, "protein_g": 120, "carb_g": 230, "fat_g": 60}
    r = await api.c.put("/v1/me/profile", json=profile)
    assert r.status_code == 403 and r.json()["error"]["code"] == "consent_required"
    await api.c.post("/v1/me/consents", json={"type": "sensitive", "version": "1", "agreed": True})
    assert (await api.c.get("/v1/me/consents")).json() == ["sensitive"]
    r = await api.c.put("/v1/me/profile", json={**profile, "kcal": 900})
    assert r.status_code == 422 and r.json()["error"]["code"] == "target_too_low"
    r = await api.c.put("/v1/me/profile", json={**profile, "allergen_codes": ["unknown"]})
    assert r.status_code == 422 and r.json()["error"]["code"] == "validation_error"
    r = await api.c.put("/v1/me/profile", json={**profile, "goal_type": "fat_loss"})
    assert r.status_code == 422
    r = await api.c.put(
        "/v1/me/profile", json={**profile, "workout_time": "evening", "goal_type": "muscle"}
    )
    assert r.status_code == 200
    got = (await api.c.get("/v1/me/profile")).json()
    assert got["kcal"] == 2000 and got["workout_time"] == "evening"
    assert got["goal_type"] == "muscle"
    tofu = catalog["food_ids"]["tofu"]
    r = await api.c.put("/v1/me/profile", json={**profile, "dislike_food_ids": [tofu]})
    assert r.json()["dislike_foods"] == [
        {"id": tofu, "name": "테스트두부", "aisle_code": "dairy_egg"}
    ]


async def test_search_foods_and_dishes(api, catalog):
    await api.login()
    r = await api.c.get("/v1/foods/search", params={"q": "테스트두"})
    assert [f["name"] for f in r.json()] == ["테스트두부"]
    # 싫어하는 재료 찾기는 품종마다 말고 재료마다 한 줄이고, 저장한 번호는 같은 이름으로 보여요
    found = (await api.c.get("/v1/foods/dislike-search", params={"q": "테스트돼지"})).json()
    assert len(found) == 1 and found[0]["id"] == catalog["food_ids"]["pork"]
    r = await api.c.get("/v1/dishes/search", params={"q": "테스트", "role": "soup"})
    assert {d["name"] for d in r.json()} == {
        "테스트 된장국",
        "테스트 시금치국",
        "테스트 돼지고기김치찌개",
    }
    egg_roll = catalog["by_name"]["테스트 계란말이"]
    r = await api.c.get(f"/v1/dishes/{egg_roll}")
    assert r.status_code == 200
    assert r.json()["allergens"] == ["egg"]
    assert r.json()["effort"] in {"easy", "normal", "hard"}
    assert r.json()["steps"] == []  # 순서 글이 없는 메뉴
    assert all({"unit", "unit_g"} <= i.keys() for i in r.json()["ingredients"])  # 부엌 단위
    assert (await api.c.get("/v1/dishes/999999999")).status_code == 404


# ── 식단 ────────────────────────────────────────────────────────────


async def test_full_plan_flow(api, catalog, db_session):
    await api.login()
    await api.setup_profile()
    plan = await api.make_plan()
    assert plan["status"] == "ready" and plan["generator"] == "rules"
    assert plan["period"] == "days3" and len(plan["days"]) == 3  # 무료는 3일 식단
    egg_dishes = {catalog["by_name"]["테스트 계란말이"], catalog["by_name"]["테스트 계란찜"]}
    items = all_items(plan)
    assert items and not ({i["dish_id"] for i in items} & egg_dishes)  # 알레르기 메뉴 없음
    for day in plan["days"]:
        assert len(day["meals"]) == 2
        assert all(m["items"] for m in day["meals"])

    # 장보기: 진열대별 묶음 + 집에 있는지 확인 칸(간장), 가족 2명 몫
    r = await api.c.get(f"/v1/plans/{plan['id']}/shopping-list")
    assert r.status_code == 200
    week = r.json()["weeks"][0]
    assert [p["name"] for p in week["pantry"]] == ["테스트간장"]
    rice = next(i for a in week["aisles"] for i in a["items"] if i["name"] == "테스트쌀 (백미)")
    assert rice["minor"] is False  # 한 주 내내 먹는 밥은 조금 쓰는 재료가 아니에요
    assert all(i["minor"] == (i["need_g"] < 30) for a in week["aisles"] for i in a["items"])
    r = await api.c.patch(
        f"/v1/plans/{plan['id']}/shopping-list/items/{rice['id']}", json={"checked": True}
    )
    assert r.status_code == 204

    # 첫날 첫 끼니를 먹은 걸로 고치기 (직접 입력)
    day0 = plan["days"][0]
    meal = day0["meals"][0]
    r = await api.c.put(
        f"/v1/plans/{plan['id']}/meals/{meal['id']}",
        json={
            "state": "eaten",
            "items": [
                {
                    "custom_name": "편의점 샌드위치",
                    "kcal": 420,
                    "protein_g": 18,
                    "carb_g": 45,
                    "fat_g": 17,
                }
            ],
        },
    )
    assert r.status_code == 200, r.text
    out = r.json()
    eaten = out["day"]["meals"][0]
    assert eaten["state"] == "eaten" and eaten["items"][0]["name"] == "편의점 샌드위치"
    assert eaten["totals"]["kcal"] == 420
    assert isinstance(out["shopping_changed"], bool)
    # 산 쌀 줄은 다시 계산해도 checked가 유지돼요.
    r = await api.c.get(f"/v1/plans/{plan['id']}/shopping-list")
    rows = [i for w in r.json()["weeks"] for a in w["aisles"] for i in a["items"]]
    assert any(i["id"] == rice["id"] and i["checked"] for i in rows)
    # 짜 준 끼니 대신 다른 걸 먹었으니 다음 날부터 다시 짰어요. 그날 다른 끼니는 그대로예요.
    assert out["replanned_from"] == plan["days"][1]["date"]
    assert out["carry_over"] is None
    assert out["day"]["meals"][1]["items"] == day0["meals"][1]["items"]
    plan = (await api.c.get(f"/v1/plans/{plan['id']}")).json()

    # 바꾸기: 둘째 날 저녁의 메뉴 하나
    meal2 = plan["days"][1]["meals"][1]
    item = meal2["items"][0]
    r = await api.c.get(
        f"/v1/plans/{plan['id']}/meals/{meal2['id']}/alternatives", params={"item_id": item["id"]}
    )
    assert r.status_code == 200, r.text
    alts = r.json()["alternatives"]
    assert 1 <= len(alts) <= 3
    assert all(
        a["dish"]["id"] != item["dish_id"] and a["dish"]["id"] not in egg_dishes for a in alts
    )
    r = await api.c.post(
        f"/v1/plans/{plan['id']}/meals/{meal2['id']}/swap",
        json={"item_id": item["id"], "dish_id": alts[0]["dish"]["id"]},
    )
    assert r.status_code == 200, r.text
    swapped = r.json()["day"]["meals"][1]
    assert alts[0]["dish"]["id"] in [i["dish_id"] for i in swapped["items"]]

    # 알레르기 메뉴로는 못 바꿔요.
    item2 = swapped["items"][0]
    r = await api.c.post(
        f"/v1/plans/{plan['id']}/meals/{meal2['id']}/swap",
        json={"item_id": item2["id"], "dish_id": catalog["by_name"]["테스트 계란말이"]},
    )
    assert r.status_code == 422

    # 무료 바꾸기는 하루 3번이에요.
    await db_session.execute(
        update(UsageCounter).where(UsageCounter.day == today_kst()).values(swaps=3)
    )
    r = await api.c.post(
        f"/v1/plans/{plan['id']}/meals/{meal2['id']}/swap",
        json={"item_id": item2["id"], "dish_id": alts[-1]["dish"]["id"]},
    )
    assert r.status_code == 429 and r.json()["error"]["code"] == "limit_reached"

    # 무료 3일 식단은 하루 2번. 7일 식단은 유료라 무료가 week로 보내면 3일로 만들어요.
    start = today_kst().isoformat()
    r = await api.c.post("/v1/plans", json={"period": "week", "start_date": start})
    assert r.status_code == 202
    await api.run_pending()
    second = (await api.c.get(f"/v1/plans/{r.json()['plan_id']}")).json()
    assert second["period"] == "days3" and len(second["days"]) == 3
    r = await api.c.post("/v1/plans", json={"period": "days3", "start_date": start})
    assert r.status_code == 429 and r.json()["error"]["code"] == "limit_reached"
    # 한 달 식단은 이제 없어요
    r = await api.c.post("/v1/plans", json={"period": "month", "start_date": start})
    assert r.status_code == 422

    r = await api.c.get("/v1/plans")
    assert {p["id"] for p in r.json()} == {plan["id"], second["id"]}


async def test_skipped_meal_replans_from_tomorrow_and_advises(api):
    await api.login()
    await api.setup_profile()
    plan = await api.make_plan()
    day0 = plan["days"][0]
    # 두 끼 모두 안 먹으면: 단백질을 다음 날로 넘기지 않고, 오늘은 그대로, 내일부터 다시 짜요.
    for meal in day0["meals"]:
        r = await api.c.put(f"/v1/plans/{plan['id']}/meals/{meal['id']}", json={"state": "skipped"})
        assert r.status_code == 200
    out = r.json()
    assert out["carry_over"] is None
    assert out["replanned_from"] == plan["days"][1]["date"]
    assert out["day"]["advice"]["short_g"] > 0  # 간식 권고만
    got = (await api.c.get(f"/v1/plans/{plan['id']}")).json()
    assert got["days"][1]["targets"]["protein_g"] == plan["days"][1]["targets"]["protein_g"]
    assert got["days"][0]["totals"]["kcal"] == 0
    assert all(m["items"] for m in got["days"][1]["meals"])
    # 마지막 날을 안 먹으면 다시 짤 날이 없어요
    last = got["days"][-1]["meals"][0]
    r = await api.c.put(f"/v1/plans/{plan['id']}/meals/{last['id']}", json={"state": "skipped"})
    assert r.json()["replanned_from"] is None


async def test_late_skip_keeps_today_and_past(api):
    """어제 끼니를 오늘 "안 먹었어요"로 적어도 오늘 메뉴는 그대로, 내일부터만 다시 짜요."""
    await api.login()
    await api.setup_profile()
    start = (today_kst() - timedelta(days=1)).isoformat()
    r = await api.c.post("/v1/plans", json={"period": "days3", "start_date": start})
    await api.run_pending()
    pid = r.json()["plan_id"]
    plan = (await api.c.get(f"/v1/plans/{pid}")).json()
    meal = plan["days"][0]["meals"][-1]
    r = await api.c.put(f"/v1/plans/{pid}/meals/{meal['id']}", json={"state": "skipped"})
    assert r.json()["replanned_from"] == plan["days"][2]["date"]
    got = (await api.c.get(f"/v1/plans/{pid}")).json()
    assert got["days"][1]["meals"] == plan["days"][1]["meals"]
    # 앞날 끼니를 미리 안 먹는다고 적으면 그 다음 날부터예요
    meal = got["days"][2]["meals"][0]
    r = await api.c.put(f"/v1/plans/{pid}/meals/{meal['id']}", json={"state": "skipped"})
    assert r.json()["replanned_from"] is None


async def test_next_plan_rests_recent_dishes(api, monkeypatch):
    """다음 식단은 최근 먹은 메뉴를 빼고 골라요. 안 먹은 끼니의 메뉴는 다시 나와도 돼요."""
    from app.services import plans as svc

    await api.login()
    await api.setup_profile()
    plan = await api.make_plan("days3")
    last = plan["days"][-1]["meals"][-1]
    r = await api.c.put(f"/v1/plans/{plan['id']}/meals/{last['id']}", json={"state": "skipped"})
    assert r.status_code == 200
    plan = (await api.c.get(f"/v1/plans/{plan['id']}")).json()
    days: dict[int, str] = {}  # 메뉴 → 마지막으로 먹은 날
    for d in plan["days"]:
        for m in d["meals"]:
            if m["state"] != "skipped":
                days |= {i["dish_id"]: d["date"] for i in m["items"]}
    victim = next(iter(days))

    rested, used = [], []
    real = svc.plan_days_with_basket

    def fake_rest(dishes, eaten, start):
        rested.append(({k: v.isoformat() for k, v in eaten.items()}, start))
        return [d for d in dishes if d.id != victim]

    def spy(allowed, *args, **kw):
        used.append({d.id for d in allowed})
        return real(allowed, *args, **kw)

    monkeypatch.setattr(svc, "drop_resting", fake_rest)
    monkeypatch.setattr(svc, "plan_days_with_basket", spy)
    start = today_kst() + timedelta(days=3)
    r = await api.c.post("/v1/plans", json={"period": "days3", "start_date": start.isoformat()})
    assert r.status_code == 202, r.text
    await api.run_pending()
    assert rested == [(days, start)]
    assert len(used) == 1 and victim not in used[0]


async def test_plan_left_by_dead_server_fails_and_gives_count_back(api, db_session):
    """만들던 서버가 꺼지면 앱이 끝없이 기다리지 않게 실패로 끝내고 횟수를 돌려줘요."""
    from app.services import plans as svc

    await api.login()
    await api.setup_profile()
    start = today_kst().isoformat()
    r = await api.c.post("/v1/plans", json={"period": "days3", "start_date": start})
    pid = r.json()["plan_id"]
    api.pending.pop().close()  # 만들기가 시작도 못 하고 서버가 꺼진 셈
    assert (await api.c.get(f"/v1/plans/{pid}")).json()["status"] == "generating"

    async def used() -> int:
        return (
            await db_session.execute(
                select(UsageCounter.plans_generated)
                .join(Plan, Plan.user_id == UsageCounter.user_id)
                .where(Plan.id == uuid.UUID(pid), UsageCounter.day == today_kst())
            )
        ).scalar_one()

    assert await used() == 1
    await db_session.execute(
        update(Plan)
        .where(Plan.id == uuid.UUID(pid))
        .values(created_at=Plan.created_at - svc.STALE_AFTER * 2)
    )
    await db_session.commit()
    db_session.expire_all()
    # 이 서버가 아직 만들고 있으면 오래 걸려도 기다려요
    svc._running.add(uuid.UUID(pid))
    assert (await api.c.get(f"/v1/plans/{pid}")).json()["status"] == "generating"
    svc._running.discard(uuid.UUID(pid))
    for _ in range(2):
        assert (await api.c.get(f"/v1/plans/{pid}")).json()["status"] == "failed"
    db_session.expire_all()
    assert await used() == 0


async def test_contact_shown_only_when_email(api, monkeypatch):
    from app.config import get_settings

    await api.login()
    monkeypatch.setattr(get_settings(), "legal_contact", "help@example.com")
    ent = (await api.c.get("/v1/me/entitlements")).json()
    assert ent["contact"] == "help@example.com"
    monkeypatch.setattr(get_settings(), "legal_contact", "앱 설정의 문의하기")
    assert (await api.c.get("/v1/me/entitlements")).json()["contact"] is None


async def test_plans_are_private(api):
    await api.login("owner")
    await api.setup_profile()
    plan = await api.make_plan()
    await api.login("other")
    assert (await api.c.get(f"/v1/plans/{plan['id']}")).status_code == 404
    meal = plan["days"][0]["meals"][0]
    r = await api.c.put(f"/v1/plans/{plan['id']}/meals/{meal['id']}", json={"state": "skipped"})
    assert r.status_code == 404


async def test_delete_plan_hides_it_but_keeps_ai_trial_used(api, catalog, db_session):
    dishes = list((await load_dishes(db_session, catalog["dish_ids"])).values())
    api.env.llm_factory = lambda: RolePickLLM(dishes)
    await api.login("deleter")
    await api.c.post(
        "/v1/me/consents", json={"type": "ai_transfer", "version": "1", "agreed": True}
    )
    await api.setup_profile()
    plan = await api.make_plan()
    assert plan["generator"] == "llm"
    assert (await api.c.get(f"/v1/plans/{plan['id']}/shopping-list")).status_code == 200

    # 다른 사람은 못 지워요
    await api.login("stranger")
    assert (await api.c.delete(f"/v1/plans/{plan['id']}")).status_code == 404

    await api.login("deleter")
    assert (await api.c.delete(f"/v1/plans/{plan['id']}")).status_code == 204
    assert (await api.c.get("/v1/plans")).json() == []
    assert (await api.c.get(f"/v1/plans/{plan['id']}")).status_code == 404
    assert (await api.c.delete(f"/v1/plans/{plan['id']}")).status_code == 404
    meals = await db_session.scalar(
        select(func.count()).select_from(MealRow).where(MealRow.plan_id == plan["id"])
    )
    assert meals == 0
    # 지워도 무료 AI 첫 식단 체험은 다시 생기지 않아요
    assert (await api.c.get("/v1/me/entitlements")).json()["ai_plan_available"] is False


async def test_ai_plan_without_separate_consent_and_logs_calls(api, catalog, db_session):
    dishes = list((await load_dishes(db_session, catalog["dish_ids"])).values())
    api.env.llm_factory = lambda: RolePickLLM(dishes)
    # AI 전송은 따로 동의받지 않아요 (개인정보처리방침에 알려요)
    await api.login("ai-user")
    await api.setup_profile()
    plan = await api.make_plan()
    assert plan["generator"] == "llm"
    calls = await db_session.scalar(
        select(func.count()).select_from(LlmCall).where(LlmCall.plan_id == plan["id"])
    )
    assert calls == 1
    row = await db_session.get(Plan, plan["id"])
    assert row.llm_model == "fake-llm"


async def test_free_user_gets_ai_only_for_first_plan(api, catalog, db_session):
    dishes = list((await load_dishes(db_session, catalog["dish_ids"])).values())
    api.env.llm_factory = lambda: RolePickLLM(dishes)
    await api.login("free-user")
    await api.c.post(
        "/v1/me/consents", json={"type": "ai_transfer", "version": "1", "agreed": True}
    )
    await api.setup_profile()
    assert (await api.c.get("/v1/me/entitlements")).json()["ai_plan_available"] is True
    first = await api.make_plan()
    assert first["generator"] == "llm"
    assert (await api.c.get("/v1/me/entitlements")).json()["ai_plan_available"] is False

    # 무료는 주 1번이라, 다음 주가 된 것처럼 사용량을 비워요
    await db_session.execute(delete(UsageCounter))
    start = today_kst().isoformat()
    r = await api.c.post(
        "/v1/plans",
        json={"period": "week", "start_date": start, "request_note": "국물 요리는 적게"},
    )
    assert r.status_code == 202, r.text
    await api.run_pending()
    second = (await api.c.get(f"/v1/plans/{r.json()['plan_id']}")).json()
    assert second["generator"] == "rules"
    assert second["request_note"] is None  # 규칙 식단은 메모를 안 읽어서 저장하지 않아요
    calls = await db_session.scalar(
        select(func.count()).select_from(LlmCall).where(LlmCall.plan_id == second["id"])
    )
    assert calls == 0


async def test_meal_prep_plan_repeats_lunch(api, catalog, db_session):
    await api.login("prep-user")
    await api.setup_profile()  # 하루 2끼: 0 점심, 1 저녁
    start = today_kst().isoformat()
    r = await api.c.post(
        "/v1/plans",
        json={"period": "week", "start_date": start, "meal_prep": {"slots": [9], "batch_days": 3}},
    )
    assert r.status_code == 422 and r.json()["error"]["code"] == "validation_error"
    r = await api.c.post(
        "/v1/plans",
        json={"period": "week", "start_date": start, "meal_prep": {"slots": [0], "batch_days": 8}},
    )
    assert r.status_code == 422  # 냉동 보관 기준으로 7일분까지

    r = await api.c.post(
        "/v1/plans",
        json={"period": "week", "start_date": start, "meal_prep": {"slots": [0], "batch_days": 3}},
    )
    assert r.status_code == 202, r.text
    await api.run_pending()
    plan = (await api.c.get(f"/v1/plans/{r.json()['plan_id']}")).json()
    assert plan["meal_prep"] == {"slots": [0], "batch_days": 3}
    lunches = [[(i["dish_id"], i["portion"]) for i in d["meals"][0]["items"]] for d in plan["days"]]
    # 무료 3일 식단이라 3일 묶음 하나예요
    assert len(lunches) == 3 and lunches[0] and lunches[0] == lunches[1] == lunches[2]
    assert all(d["meals"][0]["state"] == "locked" for d in plan["days"])


async def test_lunchbox_plan_skips_soup_at_lunch(api, catalog):
    await api.login("lunchbox-user")
    await api.setup_profile()  # 하루 2끼: 0 점심, 1 저녁
    start = today_kst().isoformat()
    r = await api.c.post(
        "/v1/plans", json={"period": "week", "start_date": start, "lunchbox": True}
    )
    assert r.status_code == 202, r.text
    await api.run_pending()
    plan = (await api.c.get(f"/v1/plans/{r.json()['plan_id']}")).json()
    assert plan["lunchbox"] is True
    lunch = [i["name"] for d in plan["days"] for i in d["meals"][0]["items"]]
    assert lunch and not any(n.endswith(("국", "찌개", "죽")) for n in lunch)


async def test_plan_is_easy_cooking_by_default(api, catalog, db_session):
    # 돼지수육을 어려운 요리로 표시해요. 쉬운 요리 식단(기본)에는 안 나와요.
    # (달걀 알레르기로 계란말이가 빠져도 어렵지 않은 고기 반찬이 4개 남아요)
    hard = {catalog["by_name"]["테스트 돼지수육"]}
    for dish_id in hard:
        (await db_session.get(DishRow, dish_id)).tags = ["어려운요리"]
    await db_session.flush()
    await api.login("easy-user")
    await api.setup_profile()
    start = today_kst().isoformat()
    r = await api.c.post("/v1/plans", json={"period": "week", "start_date": start})
    assert r.status_code == 202, r.text
    await api.run_pending()
    plan = (await api.c.get(f"/v1/plans/{r.json()['plan_id']}")).json()
    assert plan["easy_cooking"] is True
    used = {i["dish_id"] for d in plan["days"] for m in d["meals"] for i in m["items"]}
    assert used and not (used & hard)


async def test_webhook_turns_on_premium_and_week_plan(api):
    body = await api.login()
    user_id = body["user"]["id"]
    expires = int((datetime.now(UTC) + timedelta(days=30)).timestamp() * 1000)
    event = {
        "event": {
            "type": "INITIAL_PURCHASE",
            "app_user_id": user_id,
            "entitlement_ids": ["premium"],
            "product_id": "monthly",
            "store": "APP_STORE",
            "expiration_at_ms": expires,
        }
    }
    r = await api.c.post("/v1/webhooks/revenuecat", json=event, headers={"Authorization": "wrong"})
    assert r.status_code == 401
    r = await api.c.post(
        "/v1/webhooks/revenuecat", json=event, headers={"Authorization": WEBHOOK_SECRET}
    )
    assert r.status_code == 200
    ent = (await api.c.get("/v1/me/entitlements")).json()
    assert ent["premium"] is True and ent["product_id"] == "monthly"

    await api.setup_profile()
    start = today_kst().isoformat()
    r = await api.c.post("/v1/plans", json={"period": "week", "start_date": start})
    assert r.status_code == 202
    await api.run_pending()
    plan = (await api.c.get(f"/v1/plans/{r.json()['plan_id']}")).json()
    assert plan["period"] == "week" and len(plan["days"]) == 7  # 유료는 7일 식단

    event["event"]["type"] = "EXPIRATION"
    event["event"]["expiration_at_ms"] = int(datetime.now(UTC).timestamp() * 1000) - 1000
    await api.c.post(
        "/v1/webhooks/revenuecat", json=event, headers={"Authorization": WEBHOOK_SECRET}
    )
    assert (await api.c.get("/v1/me/entitlements")).json()["premium"] is False


async def test_entitlement_refresh_reads_store(api):
    await api.login()
    api.rc.state = EntitlementState(
        True, datetime.now(UTC) + timedelta(days=365), "yearly", "PLAY_STORE"
    )
    r = await api.c.post("/v1/me/entitlements/refresh")
    assert r.status_code == 200 and r.json()["premium"] is True


async def test_delete_me_removes_everything(api, db_session):
    body = await api.login()
    await api.setup_profile()
    plan = await api.make_plan()
    r = await api.c.delete("/v1/me")
    assert r.status_code == 204
    assert (await api.c.get("/v1/me/profile")).status_code == 401
    assert await db_session.get(Plan, plan["id"]) is None
    r = await api.c.post("/v1/auth/refresh", json={"refresh_token": body["refresh_token"]})
    assert r.status_code == 401
    # 같은 카카오 계정으로 다시 로그인하면 새 사용자예요.
    assert (await api.login())["user"]["is_new"] is True


async def test_validation_error_shape(api):
    await api.login()
    r = await api.c.post("/v1/plans", json={"period": "year", "start_date": "2027-01-01"})
    assert r.status_code == 422
    assert r.json()["error"]["code"] == "validation_error"
    r = await api.c.post("/v1/plans", json={"period": "week", "start_date": "2027-01-01"})
    assert r.status_code == 409 and r.json()["error"]["code"] == "profile_required"


async def test_openapi_lists_spec_paths(api):
    paths = set((await api.c.get("/openapi.json")).json()["paths"])
    expected = {
        "/v1/auth/kakao",
        "/v1/auth/apple",
        "/v1/auth/refresh",
        "/v1/me",
        "/v1/me/profile",
        "/v1/me/consents",
        "/v1/me/entitlements",
        "/v1/me/entitlements/refresh",
        "/v1/foods/search",
        "/v1/dishes/search",
        "/v1/dishes/{dish_id}",
        "/v1/plans",
        "/v1/plans/{plan_id}",
        "/v1/plans/{plan_id}/meals/{meal_id}",
        "/v1/plans/{plan_id}/meals/{meal_id}/alternatives",
        "/v1/plans/{plan_id}/meals/{meal_id}/swap",
        "/v1/plans/{plan_id}/shopping-list",
        "/v1/plans/{plan_id}/shopping-list/items/{item_id}",
        "/v1/webhooks/revenuecat",
        "/health",
    }
    assert expected <= paths


def _paths(app) -> set[str]:
    return set(app.openapi()["paths"])


def test_dev_login_only_in_local(monkeypatch):
    from app.config import get_settings

    monkeypatch.setattr(get_settings(), "app_env", "local")
    assert "/v1/auth/dev" in _paths(create_app())
    for env in ("production", "test", "staging"):
        monkeypatch.setattr(get_settings(), "app_env", env)
        assert "/v1/auth/dev" not in _paths(create_app())


async def test_dev_login_issues_tokens(db_session, monkeypatch):
    from app.config import get_settings

    monkeypatch.setattr(get_settings(), "app_env", "local")
    app = create_app()

    async def same_session():
        yield db_session

    app.dependency_overrides[get_session] = same_session
    async with httpx.AsyncClient(
        transport=httpx.ASGITransport(app=app), base_url="http://test"
    ) as c:
        first = (await c.post("/v1/auth/dev", json={"name": "tester"})).json()
        again = (await c.post("/v1/auth/dev", json={"name": "tester"})).json()
        assert first["user"]["is_new"] is True
        assert again["user"]["is_new"] is False
        assert again["user"]["id"] == first["user"]["id"]
        bad = await c.post("/v1/auth/dev", json={"name": "Bad Name!"})
        assert bad.status_code == 422
        # 개발용 계정은 모든 기능을 점검할 수 있게 유료예요
        c.headers["Authorization"] = f"Bearer {again['access_token']}"
        ent = (await c.get("/v1/me/entitlements")).json()
        assert ent["premium"] is True
        assert ent["ai_plan_available"] is True

    # 개발용 계정은 식단 만들기·바꾸기 횟수 제한을 받지 않아요 (세기는 해요)
    import uuid

    from app.api.errors import ApiError
    from app.services import usage
    from app.services.revenuecat import get_subscription, is_dev_account

    uid = uuid.UUID(again["user"]["id"])
    assert is_dev_account(await get_subscription(db_session, uid))
    row = await usage.counter(db_session, uid, today_kst())
    row.plans_generated = usage.FREE_PLANS_PER_DAY
    row.swaps = 99
    with pytest.raises(ApiError):
        await usage.check_and_count_plan(db_session, uid, premium=False)
    await usage.check_and_count_plan(db_session, uid, premium=False, unlimited=True)
    assert row.plans_generated == usage.FREE_PLANS_PER_DAY + 1
    # 구독자는 횟수 제한이 없어요
    row.plans_generated = 500
    await usage.check_and_count_plan(db_session, uid, premium=True)
    with pytest.raises(ApiError):
        await usage.check_swap(db_session, uid, premium=False)
    await usage.check_swap(db_session, uid, premium=False, unlimited=True)


# ── 입맛 ────────────────────────────────────────────────────────────


async def test_taste_onboarding_and_learning(api, catalog, db_session):
    import uuid as uuid_mod

    from sqlalchemy import select

    from app.models import DishPref

    await api.login()
    await api.setup_profile()
    egg_dishes = {catalog["by_name"]["테스트 계란말이"], catalog["by_name"]["테스트 계란찜"]}

    # 1단계: 알레르기 메뉴 없이 골고루
    r = await api.c.get("/v1/taste/round1")
    assert r.status_code == 200, r.text
    r1 = r.json()["dishes"]
    assert r1 and not ({d["id"] for d in r1} & egg_dishes)
    assert all(d["hint"] is not None for d in r1)

    # 2단계: 1단계 메뉴는 다시 안 나와요
    chicken = catalog["by_name"]["테스트 닭가슴살구이"]
    pork = catalog["by_name"]["테스트 돼지수육"]
    shown = [d["id"] for d in r1]
    r = await api.c.post(
        "/v1/taste/round2", json={"liked": [chicken], "disliked": [pork], "shown": shown}
    )
    assert r.status_code == 200, r.text
    r2 = r.json()["dishes"]
    assert not ({d["id"] for d in r2} & (set(shown) | {chicken, pork} | egg_dishes))

    # 3단계: 요약과 하루 식단 예시 (저장 안 함)
    r = await api.c.post("/v1/taste/preview", json={"liked": [chicken], "disliked": [pork]})
    assert r.status_code == 200, r.text
    out = r.json()
    assert out["likes"] == ["구이"]  # 테스트 재료 이름은 단백질 재료로 안 잡혀서 조리 종류만
    assert len(out["meals"]) == 2 and all(m["items"] for m in out["meals"])
    assert (await api.c.get("/v1/me/taste")).json()["count"] == 0

    # 저장: 모르는 메뉴 번호는 버려요
    r = await api.c.put("/v1/me/taste", json={"liked": [chicken, 999999], "disliked": [pork]})
    assert r.status_code == 200, r.text
    assert r.json()["count"] == 2 and r.json()["likes"] == ["구이"]

    # 식단 스냅샷에 입맛이 남아요
    plan = await api.make_plan()
    from app.models import Plan

    row = await db_session.get(Plan, uuid_mod.UUID(plan["id"]))
    assert row.targets_snapshot["taste"] == {str(chicken): 1.0, str(pork): -1.0}

    # 바꾸기: 뺀 메뉴는 점수가 내려가고 고른 메뉴는 올라가요
    # 식단 id에 따라 메뉴가 달라서, 다른 메뉴 후보가 있는 첫 메뉴로 해요
    found = None
    for day in plan["days"]:
        for meal in day["meals"]:
            for item in meal["items"]:
                r = await api.c.get(
                    f"/v1/plans/{plan['id']}/meals/{meal['id']}/alternatives",
                    params={"item_id": item["id"]},
                )
                if r.status_code == 200 and r.json()["alternatives"]:
                    found = (meal, item, r.json()["alternatives"][0]["dish"]["id"])
                    break
            if found:
                break
        if found:
            break
    assert found
    meal, item, new_id = found
    r = await api.c.post(
        f"/v1/plans/{plan['id']}/meals/{meal['id']}/swap",
        json={"item_id": item["id"], "dish_id": new_id},
    )
    assert r.status_code == 200, r.text
    rows = await db_session.execute(select(DishPref.dish_id, DishPref.score))
    scores = dict(rows.all())
    before = {chicken: 1.0, pork: -1.0}
    assert scores[new_id] == min(1.0, before.get(new_id, 0.0) + 0.3)
    old = item["dish_id"]
    assert scores[old] == max(-1.0, before.get(old, 0.0) - 0.3)


async def test_next_plan_starts_from_leftovers_still_fresh(api, catalog, db_session):
    """앞 식단에서 산다고 체크하고 남은 재료는 보관 기간 안이면 다음 식단으로 넘겨요."""
    await api.login("carry-user")
    await api.setup_profile()
    first = await api.make_plan()
    rows = {
        r.food_id: r
        for r in (
            await db_session.execute(
                select(ShoppingItem).where(ShoppingItem.plan_id == uuid.UUID(first["id"]))
            )
        ).scalars()
    }
    pork, spinach = catalog["food_ids"]["pork"], catalog["food_ids"]["spinach"]
    # 돼지고기는 남았고(냉동해 두면 한 달), 시금치는 열흘 전에 사서 이미 상했어요.
    for food_id, bought_on in ((pork, None), (spinach, today_kst() - timedelta(days=10))):
        row = rows.get(food_id) or ShoppingItem(
            plan_id=uuid.UUID(first["id"]), food_id=food_id, need_g=0.0, aisle_code="veg"
        )
        row.checked, row.leftover_g, row.bought_on = True, 400.0, bought_on
        db_session.add(row)
    # 체크하지 않은 줄은 넘기지 않아요
    tofu_row = rows.get(catalog["food_ids"]["tofu"])
    if tofu_row is not None:
        tofu_row.checked, tofu_row.leftover_g = False, 300.0
    await db_session.flush()

    # 식단 끝 무렵 "남은 재료로 이어서 만들기"에 보여 줄 재료: 아직 먹을 수 있는 돼지고기만
    r = await api.c.get(f"/v1/plans/{first['id']}/next-leftovers")
    assert r.status_code == 200
    body = r.json()
    assert len(body["items"]) == 1 and body["items"][0]["grams"] == 400.0
    assert body["start_date"] > first["start_date"]

    await db_session.execute(delete(UsageCounter))
    second = await api.make_plan()
    r = await api.c.get(f"/v1/plans/{second['id']}/shopping-list")
    items = [i for a in r.json()["weeks"][0]["aisles"] for i in a["items"]]
    carried = [i for i in items if i["carried_until"]]
    assert [i["food_id"] for i in carried] == [pork]
    pork_row = carried[0]
    assert pork_row["checked"] is True
    assert pork_row["carried_until"] == (today_kst() + timedelta(days=29)).isoformat()
    assert pork_row["need_g"] > 0  # 남은 돼지고기를 이번 식단에서 먼저 써요
    assert pork_row["keep_tip"] == "냉장 3일 · 늦게 먹을 양은 산 날 냉동"
    tofu = [i for i in items if i["food_id"] == catalog["food_ids"]["tofu"]]
    assert all(i["keep_tip"] == "4일 안에 먹기" for i in tofu)

    # 집에 없다고 체크를 풀면 새로 살 줄이 돼요
    r = await api.c.patch(
        f"/v1/plans/{second['id']}/shopping-list/items/{pork_row['id']}", json={"checked": False}
    )
    assert r.status_code == 204
    r = await api.c.get(f"/v1/plans/{second['id']}/shopping-list")
    items = [i for a in r.json()["weeks"][0]["aisles"] for i in a["items"]]
    row = next(i for i in items if i["id"] == pork_row["id"])
    assert row["carried_until"] is None and row["checked"] is False
    assert row["buy_label"] is not None and row["need_g"] > 0


async def test_soup_and_side_are_one_serving(catalog, db_session):
    """국·반찬은 양을 바꾸지 않고 늘 1인분이에요. 주메뉴는 양으로 목표를 맞춰요."""
    dishes = (await load_dishes(db_session, catalog["dish_ids"])).values()
    for d in dishes:
        if d.slot_role in ("soup", "side") and "기본밥" not in d.tags:
            assert d.portion_choices == (1.0,), d.name_ko
    assert any(d.slot_role == "main" and d.portion_choices != (1.0,) for d in dishes)


async def test_breakfast_is_logged_not_planned(api):
    await api.login()
    await api.setup_profile(meals_per_day=3, allergen_codes=[])
    plan = await api.make_plan()
    for day in plan["days"]:
        breakfast = day["meals"][0]
        assert breakfast["label"] == "아침" and breakfast["state"] == "log"
        assert breakfast["items"] == []  # 아침은 먹고 기록해요
        assert all(m["items"] for m in day["meals"][1:])
    # 아침을 기록해도 그날 점심·저녁 메뉴는 그대로예요
    day0 = plan["days"][0]
    r = await api.c.put(
        f"/v1/plans/{plan['id']}/meals/{day0['meals'][0]['id']}",
        json={
            "state": "eaten",
            "items": [
                {"custom_name": "크루아상", "kcal": 900, "protein_g": 12, "carb_g": 90, "fat_g": 50}
            ],
        },
    )
    out = r.json()
    assert out["replanned_from"] is None
    assert out["day"]["meals"][1]["items"] == day0["meals"][1]["items"]
    assert out["day"]["meals"][2]["items"] == day0["meals"][2]["items"]


async def test_eating_out_does_not_add_shopping(api, catalog):
    """사 먹은 메뉴의 재료가 장보기에 들어가면 안 돼요 (2027-01-01)."""
    await api.login()
    await api.setup_profile(meals_per_day=3, allergen_codes=[])
    plan = await api.make_plan()

    async def rows():
        r = await api.c.get(f"/v1/plans/{plan['id']}/shopping-list")
        items = [i for w in r.json()["weeks"] for a in w["aisles"] for i in a["items"]]
        return {i["name"]: i["need_g"] for i in items}

    before = await rows()
    meal = plan["days"][0]["meals"][0]
    assert meal["state"] == "log"
    eaten = [{"dish_id": catalog["by_name"]["테스트 돼지수육"], "portion": 1.5}]
    url = f"/v1/plans/{plan['id']}/meals/{meal['id']}"
    r = await api.c.put(url, json={"state": "eaten", "items": eaten})
    assert r.status_code == 200, r.text
    assert await rows() == before and r.json()["shopping_changed"] is False

    # 짜 준 메뉴를 그대로 먹으면 산 재료를 쓴 거라 장보기에 그대로 남아요
    lunch = plan["days"][0]["meals"][1]
    r = await api.c.put(f"/v1/plans/{plan['id']}/meals/{lunch['id']}", json={"state": "eaten"})
    assert await rows() == before


async def test_meals_and_shopping_show_cost(api, catalog, db_session, monkeypatch):
    """짜 준 끼니에는 재료비가, 장보기에는 다 살 때 금액이 보여요. 밖에서 먹으면 안 보여요."""
    from app.display import buy_label

    names = (await db_session.execute(select(Food.name_ko))).scalars().all()
    table = {buy_label(n): 1000.0 for n in names}
    monkeypatch.setattr("app.food_prices.food_prices", lambda: table)
    monkeypatch.setattr("app.api.plans.food_prices", lambda: table)
    await api.login()
    await api.setup_profile(meals_per_day=3, allergen_codes=[])
    plan = await api.make_plan()
    breakfast, lunch = plan["days"][0]["meals"][:2]
    assert breakfast["cost_won"] is None  # 먹고 기록 끼니
    assert lunch["cost_won"] > 0 and lunch["cost_missing"] == []

    week = (await api.c.get(f"/v1/plans/{plan['id']}/shopping-list")).json()["weeks"][0]
    items = [i for a in week["aisles"] for i in a["items"]]
    assert all(i["price_won"] > 0 for i in items)
    assert abs(week["cost_won"] - sum(i["price_won"] for i in items)) <= 50 * len(items) + 50

    eaten = [{"dish_id": catalog["by_name"]["테스트 돼지수육"], "portion": 1}]
    url = f"/v1/plans/{plan['id']}/meals/{breakfast['id']}"
    r = await api.c.put(url, json={"state": "eaten", "items": eaten})
    assert r.json()["day"]["meals"][0]["cost_won"] is None


async def test_eat_out_roulette_skips_allergens(api, db_session):
    from app.eat_out import eat_out_menus
    from app.models import LogFood

    for m in {m.log_code: m for m in eat_out_menus()}.values():
        if await db_session.scalar(select(LogFood.id).where(LogFood.code == m.log_code)) is None:
            db_session.add(
                LogFood(
                    code=m.log_code,
                    kind="dish",
                    name_ko=m.name,
                    kcal=100,
                    protein=5,
                    carb=10,
                    fat=3,
                )
            )
    await db_session.commit()
    await api.login()
    everything = {m["name"]: m for m in (await api.c.get("/v1/eat-out")).json()}
    assert "공기밥" not in everything and len(everything) > 80
    kimchi = everything["김치찌개"]
    assert kimchi["category"] == "한식" and kimchi["per_serving"]["kcal"] > 0
    await api.setup_profile(allergen_codes=["pork", "wheat"])
    names = {m["name"] for m in (await api.c.get("/v1/eat-out")).json()}
    bad = {m.name for m in eat_out_menus() if m.allergens & {"pork", "wheat"}}
    assert names and names < set(everything) and not names & bad


async def test_search_eaten_mixes_home_and_mfds(api, db_session):
    from app.models import LogFood

    db_session.add_all(
        [
            LogFood(
                code="T-P1",
                kind="processed",
                name_ko="테스트 닭가슴살 바",
                maker="테스트식품",
                kcal=200,
                protein=30,
                carb=10,
                fat=5,
                serving_g=50,
            ),
            LogFood(
                code="T-D1",
                kind="dish",
                name_ko="테스트 된장찌개 (식당)",
                kcal=80,
                protein=6,
                carb=5,
                fat=3,
                serving_g=None,
                package_g=None,
            ),
        ]
    )
    await db_session.commit()
    await api.login()
    r = await api.c.get("/v1/eaten/search", params={"q": "테스트"})
    assert r.status_code == 200, r.text
    got = r.json()
    groups = {g["group"] for g in got}
    assert {"home", "dish", "processed"} <= groups
    bar = next(g for g in got if g["name"] == "테스트 닭가슴살 바")
    assert bar["per_serving"]["protein_g"] == 15  # 100g당 30g × 50g
    soup = next(g for g in got if g["name"].startswith("테스트 된장찌개 (식당)"))
    assert soup["serving_g"] == 100 and soup["dish_id"] is None


@pytest.mark.parametrize("indexed", [True, False])
async def test_eaten_search_while_typing_and_spacing(api, db_session, monkeypatch, indexed):
    """치는 중인 한글(감잦, 감자졸)과 띄어쓰기가 달라도 감자조림이 나와요 (2026-12-25)."""

    # 색인을 만드는 중(indexed=False)에도 결과가 같아야 해요
    async def ready(session):
        return indexed

    monkeypatch.setattr("app.api.catalog.grams_ready", ready)
    from app.models import LogFood

    db_session.add_all(
        LogFood(code=f"T-S{i}", kind=kind, name_ko=name, kcal=100, protein=2, carb=20, fat=1)
        for i, (kind, name) in enumerate(
            [("dish", "검색용 감자조림"), ("processed", "검색용감자칩"), ("dish", "반찬_검색감자")]
        )
    )
    await db_session.commit()
    await api.login()

    async def names(q):
        r = await api.c.get("/v1/eaten/search", params={"q": q})
        assert r.status_code == 200, r.text
        return [g["name"] for g in r.json()]

    for q in ("검색용감자조림", "검색용 감자 조림", "검색용감자조ㄹ", "검색용감자졸"):
        assert await names(q) == ["검색용 감자조림"], q
    assert set(await names("검색용 감잦")) == {"검색용 감자조림", "검색용감자칩"}
    assert await names("검색감자") == ["반찬 검색감자"]  # 표의 밑줄은 띄어쓰기로 보여줘요
    assert await names("없는음식이름") == [] and await names("ㄱ") == []


async def test_fridge_estimate_and_mark_gone(api):
    await api.login()
    await api.setup_profile()
    plan = await api.make_plan()
    assert (await api.c.get(f"/v1/plans/{plan['id']}/fridge")).json()["items"] == []
    r = await api.c.get(f"/v1/plans/{plan['id']}/shopping-list")
    rows = [i for w in r.json()["weeks"] for a in w["aisles"] for i in a["items"]]
    for row in rows:
        await api.c.patch(
            f"/v1/plans/{plan['id']}/shopping-list/items/{row['id']}", json={"checked": True}
        )
    got = (await api.c.get(f"/v1/plans/{plan['id']}/fridge")).json()["items"]
    assert got and all(g["plenty"] for g in got)  # 아직 아무것도 안 먹었어요
    assert all("g" not in g for g in got)  # 양은 보여 주지 않아요
    food = got[0]["food_id"]
    r = await api.c.patch(f"/v1/plans/{plan['id']}/fridge/{food}", json={"gone": True})
    assert r.status_code == 204
    after = (await api.c.get(f"/v1/plans/{plan['id']}/fridge")).json()["items"]
    assert food not in {g["food_id"] for g in after}
    await api.c.patch(f"/v1/plans/{plan['id']}/fridge/{food}", json={"gone": False})
    again = (await api.c.get(f"/v1/plans/{plan['id']}/fridge")).json()["items"]
    assert food in {g["food_id"] for g in again}


async def test_my_pantry_moves_items_out_of_shopping(api, catalog):
    await api.login()
    await api.setup_profile()
    got = (await api.c.get("/v1/me/pantry")).json()
    assert "테스트간장" in {p["name"] for p in got if p["on"] and p["default"]}
    tofu = catalog["food_ids"]["tofu"]
    # 간장은 끄고 두부를 찾아 넣어요
    r = await api.c.put("/v1/me/pantry", json={"food_ids": [tofu]})
    assert r.status_code == 200, r.text
    mine = {p["name"]: p for p in r.json()}
    assert mine["테스트간장"]["on"] is False and mine["테스트두부"]["default"] is False
    assert (await api.c.put("/v1/me/pantry", json={"food_ids": [999999999]})).status_code == 422
    plan = await api.make_plan()
    week = (await api.c.get(f"/v1/plans/{plan['id']}/shopping-list")).json()["weeks"][0]
    names = {i["name"] for a in week["aisles"] for i in a["items"]}
    pantry = {p["name"] for p in week["pantry"]}
    assert "테스트간장" not in pantry
    assert "테스트두부" not in names


async def test_first_day_main_ingredients(api):
    await api.login()
    await api.setup_profile()
    names = (await api.c.get("/v1/main-ingredients")).json()
    assert names and all(isinstance(n, str) for n in names)
    start = today_kst().isoformat()
    r = await api.c.post(
        "/v1/plans", json={"start_date": start, "have_items": [names[0], "없는재료"]}
    )
    assert r.status_code == 202, r.text
    await api.run_pending()
    plan = (await api.c.get(f"/v1/plans/{r.json()['plan_id']}")).json()
    assert plan["status"] == "ready"


async def _make_premium(api, user_id: str) -> None:
    expires = int((datetime.now(UTC) + timedelta(days=30)).timestamp() * 1000)
    event = {
        "event": {
            "type": "INITIAL_PURCHASE",
            "app_user_id": user_id,
            "entitlement_ids": ["premium"],
            "product_id": "monthly",
            "store": "APP_STORE",
            "expiration_at_ms": expires,
        }
    }
    r = await api.c.post(
        "/v1/webhooks/revenuecat", json=event, headers={"Authorization": WEBHOOK_SECRET}
    )
    assert r.status_code == 200


async def test_photo_finds_names_then_db_numbers(api, db_session):
    import base64

    from app.models import LogFood
    from app.planner.llm import LLMResult
    from app.services.photo import PhotoFood, PhotoGuess

    class FakeVision:
        model = "fake"

        async def complete(self, system, user, schema, *, cache_system=True):
            # 사진(이미지 블록)이 들어오고, 이름만 돌려줘요. 숫자는 서버가 지워요.
            assert user[0]["type"] == "image"
            return LLMResult(
                status="ok",
                model="fake",
                parsed=PhotoGuess(
                    foods=[
                        PhotoFood(
                            name="초코 사진테스트바 2개",
                            search="사진테스트바",
                            amount="large",
                            box=[0.1, 0.2, 0.5, 0.6],
                        )
                    ]
                ),
            )

    db_session.add(
        LogFood(
            code="T-PH",
            kind="processed",
            name_ko="사진테스트바",
            kcal=200,
            protein=20,
            carb=10,
            fat=5,
            serving_g=50,
        )
    )
    await db_session.commit()
    body = await api.login("photo")
    img = base64.b64encode(b"\xff\xd8fakejpeg").decode()
    r = await api.c.post("/v1/eaten/photo", json={"image_b64": img})
    assert r.json()["error"]["code"] == "premium_required"
    await _make_premium(api, body["user"]["id"])
    api.env.llm_factory = FakeVision
    try:
        r = await api.c.post("/v1/eaten/photo", json={"image_b64": img})
        assert r.status_code == 200, r.text
        out = r.json()
        assert out["names"] == ["초코 사진테스트바"]
        food = out["foods"][0]
        assert food["search"] == "사진테스트바" and food["portion"] == 1.5
        assert food["box"] == [0.1, 0.2, 0.5, 0.6]
        assert food["options"][0]["name"] == "사진테스트바"
        bar = next(o for o in out["options"] if o["name"] == "사진테스트바")
        assert bar["per_serving"]["kcal"] == 100.0  # 50g → DB 값으로 계산
        for _ in range(6):  # 구독 기능은 횟수 제한이 없어요
            r = await api.c.post("/v1/eaten/photo", json={"image_b64": img})
            assert r.status_code == 200, r.text
    finally:
        api.env.llm_factory = None


async def test_weekly_report_and_coach(api, db_session):
    body = await api.login("report")
    r = await api.c.get("/v1/report/weekly")
    assert r.json()["error"]["code"] == "premium_required"
    await _make_premium(api, body["user"]["id"])
    await api.setup_profile()
    start = today_kst().isoformat()
    r = await api.c.post("/v1/plans", json={"period": "days3", "start_date": start})
    await api.run_pending()
    plan = (await api.c.get(f"/v1/plans/{r.json()['plan_id']}")).json()
    meals = [m for m in plan["days"][0]["meals"] if m["items"]]
    url = f"/v1/plans/{plan['id']}/meals"
    await api.c.put(f"{url}/{meals[0]['id']}", json={"state": "skipped"})
    await api.run_pending()
    # 오늘은 아직 안 먹은 끼니가 있으면 세지 않아요
    assert (await api.c.get("/v1/report/weekly")).json()["days"] == 0
    for m in meals[1:]:
        r = await api.c.put(f"{url}/{m['id']}", json={"state": "eaten"})
        assert r.status_code == 200
    await api.run_pending()
    rep = (await api.c.get("/v1/report/weekly")).json()
    assert rep["days"] == 1 and rep["skipped_meals"] == 1
    assert rep["recorded_meals"] == rep["total_meals"] == len(meals)
    assert rep["target_protein"] > 0 and 1 <= len(rep["tips"]) <= 3
    assert rep["recorded_days"] == 1 and rep["avg_kcal"] > 0

    # 지난 날에 체크하지 않은 끼니는 먹은 걸로 치지 않고, 평균에도 그날을 안 넣어요
    from sqlalchemy import update

    from app.models import PlanMeal as MealRow

    await db_session.execute(
        update(MealRow)
        .where(MealRow.id.in_([m["id"] for m in plan["days"][0]["meals"]]))
        .values(date=today_kst() - timedelta(days=1))
    )
    await db_session.commit()
    await api.c.put(f"{url}/{meals[1]['id']}", json={"state": "planned"})
    await api.run_pending()
    rep = (await api.c.get("/v1/report/weekly")).json()
    assert (rep["days"], rep["recorded_days"], rep["avg_kcal"]) == (1, 0, 0)
    assert rep["recorded_meals"] == len(meals) - 1


async def test_tester_kakao_account_gets_premium_and_loses_it(api, monkeypatch):
    from app.config import get_settings

    monkeypatch.setattr(get_settings(), "tester_kakao_ids", "kakao-tester, 123")
    await api.login("tester")
    ent = (await api.c.get("/v1/me/entitlements")).json()
    assert ent["premium"] is True
    assert ent["ad_required"] is False
    assert ent["kakao_id"] == "kakao-tester"
    # 목록에서 빼면 다음 로그인 때 무료로 돌아가요
    monkeypatch.setattr(get_settings(), "tester_kakao_ids", "")
    await api.login("tester")
    assert (await api.c.get("/v1/me/entitlements")).json()["premium"] is False


async def test_coach_chat_uses_db_tools_and_sends_no_personal_info(api, db_session):
    from app.models import LogFood
    from app.services.coach import ChatResult

    seen: dict = {}

    class FakeChat:
        model = "fake"

        async def chat(self, system, messages, tools, run_tool):
            seen["system"] = system
            seen["messages"] = messages
            seen["today"] = await run_tool("get_today", {})
            seen["days"] = await run_tool("get_plan_days", {})
            seen["food"] = await run_tool("find_food", {"name": "코치테스트바"})
            return ChatResult(
                status="ok",
                model="fake",
                text="오늘은 **단백질**을 조금 더 챙겨 봐요.",
                tools_used=["get_today", "get_plan_days", "find_food", "get_today"],
            )

    db_session.add(
        LogFood(
            code="T-CO",
            kind="processed",
            name_ko="코치테스트바 땅콩",
            kcal=300,
            protein=30,
            carb=20,
            fat=10,
            serving_g=50,
        )
    )
    await db_session.commit()
    body = await api.login("coach")
    ask = {"messages": [{"role": "user", "text": "오늘 식단 분석해줘"}]}
    r = await api.c.post("/v1/coach/chat", json=ask)
    assert r.json()["error"]["code"] == "premium_required"
    await _make_premium(api, body["user"]["id"])
    await api.setup_profile(allergen_codes=["peanut"])
    await api.make_plan("days3")
    api.env.chat_factory = FakeChat
    try:
        hist = {
            "messages": [
                {"role": "assistant", "text": "안녕하세요"},  # 코치 말로 시작하면 버려요
                {"role": "user", "text": "저녁 뭐 먹지?"},
                {"role": "assistant", "text": "닭가슴살 어때요?"},
                {"role": "user", "text": "오늘 식단 분석해줘"},
            ]
        }
        r = await api.c.post("/v1/coach/chat", json=hist)
        assert r.status_code == 200, r.text
        out = r.json()
        assert out["reply"].startswith("오늘은")
        assert out["used"] == ["오늘 식단과 기록 참고", "3일 식단 참고", "음식 영양 찾기"]
        assert [m["role"] for m in seen["messages"]] == ["user", "assistant", "user"]
        today = seen["today"]
        assert today["target"]["kcal"] > 0 and today["meals"]
        assert all("kcal" in i for m in today["meals"] for i in m["items"])
        assert len(seen["days"]["days"]) == 3
        food = seen["food"]["foods"][0]
        assert food["per_serving"]["kcal"] == 150  # 50g → DB 값
        assert food["has_my_allergen"] is True  # 땅콩 알레르기 (무엇인지는 안 보내요)
        # 개인정보(몸무게·키·나이·user_id)는 프롬프트와 도구 결과에 없어요
        sent = repr(seen)
        for secret in ("weight", "height", "'age'", "birth", body["user"]["id"], "peanut"):
            assert secret not in sent
    finally:
        api.env.chat_factory = None
    # AI가 없으면 503
    r = await api.c.post("/v1/coach/chat", json=ask)
    assert r.status_code == 503


async def test_recent_eaten_meals_for_one_tap_record(api, catalog):
    await api.login()
    await api.setup_profile(meals_per_day=3, allergen_codes=[])
    start = today_kst()
    r = await api.c.post(
        "/v1/plans",
        json={"period": "days3", "start_date": start.isoformat(), "log_slots": [0]},
    )
    assert r.status_code == 202, r.text
    pid = r.json()["plan_id"]
    await api.run_pending()
    assert (await api.c.get("/v1/eaten/recent")).json() == []

    async def eat(day: int, slot: int, items=None):
        plan = (await api.c.get(f"/v1/plans/{pid}")).json()
        meal = plan["days"][day]["meals"][slot]
        body = {"state": "eaten"} | ({"items": items} if items else {})
        r = await api.c.put(f"/v1/plans/{pid}/meals/{meal['id']}", json=body)
        assert r.status_code == 200, r.text
        return meal["label"]

    egg = catalog["by_name"]["테스트 계란말이"]
    yogurt = {"custom_name": "그릭요거트", "kcal": 150, "protein_g": 12}
    breakfast = await eat(0, 0, [{"dish_id": egg, "portion": 1}, yogurt])
    await eat(1, 0, [yogurt, {"dish_id": egg, "portion": 1}])  # 순서만 다른 같은 끼니
    await eat(2, 0, [{"custom_name": "바나나", "kcal": 90}])
    lunch = await eat(0, 1)  # 짜 준 대로 먹은 끼니는 뒤로
    dinner = await eat(0, 2, [{"custom_name": "비빔국수", "kcal": 500}])

    def names(rows):
        return [sorted(i["name"] for i in m["items"]) for m in rows]

    got = (await api.c.get("/v1/eaten/recent", params={"label": breakfast})).json()
    assert names(got)[:3] == [["바나나"], ["그릭요거트", "테스트 계란말이"], ["비빔국수"]]
    assert got[-1]["slot_label"] == lunch
    item = next(i for i in got[1]["items"] if i["dish_id"] is None)
    assert item["nutrition"]["kcal"] == 150 and item["portion"] == 1
    # 저녁을 적을 때는 저녁에 먹은 것부터
    got = (await api.c.get("/v1/eaten/recent", params={"label": dinner})).json()
    assert names(got)[0] == ["비빔국수"]

    # 나중에 알레르기를 적으면 그 재료가 든 끼니는 권하지 않아요 (우리 메뉴와 직접 적은 이름 모두)
    await api.setup_profile(meals_per_day=3, allergen_codes=["egg", "wheat"])
    got = names((await api.c.get("/v1/eaten/recent", params={"label": breakfast})).json())
    assert ["바나나"] in got
    assert not any("테스트 계란말이" in n or "비빔국수" in n for n in got)

    # 다른 사람 기록은 안 보여요
    await api.login("u2")
    assert (await api.c.get("/v1/eaten/recent")).json() == []


async def test_extra_foods_count_in_day_totals(api, catalog):
    """식단에 없는 음식(간식·야식)도 하루 합계·리포트·코치에 들어가고, 식단을 바꿔도 남아요."""
    from app.services.coach import ChatResult

    body = await api.login("extra")
    await _make_premium(api, body["user"]["id"])
    await api.setup_profile(allergen_codes=[])
    plan = await api.make_plan("days3")
    day = plan["days"][0]
    url = f"/v1/plans/{plan['id']}"
    assert day["extras"] == []
    egg = catalog["by_name"]["테스트 계란말이"]
    items = [
        {"dish_id": egg, "portion": 1},
        {"custom_name": "초코과자", "kcal": 200, "protein_g": 2, "carb_g": 25, "fat_g": 10},
    ]
    r = await api.c.post(f"{url}/days/{day['date']}/extras", json={"items": items})
    assert r.status_code == 200, r.text
    out = r.json()
    assert [e["name"] for e in out["extras"]] == ["테스트 계란말이", "초코과자"]
    added = sum(e["nutrition"]["kcal"] for e in out["extras"])
    assert added > 200
    assert out["totals"]["kcal"] == pytest.approx(day["totals"]["kcal"] + added, abs=1.5)
    assert out["meals"] == day["meals"]  # 식단 메뉴는 그대로예요

    # 간식을 다시 적을 때는 최근 간식으로 나오고, 점심을 적을 때는 안 나와요
    got = (await api.c.get("/v1/eaten/recent", params={"label": "간식"})).json()
    assert [i["name"] for i in got[0]["items"]] == ["테스트 계란말이", "초코과자"]
    assert (await api.c.get("/v1/eaten/recent", params={"label": "점심"})).json() == []

    # 코치도 더 먹은 음식을 알아요
    seen = {}

    class FakeChat:
        model = "fake"

        async def chat(self, system, messages, tools, run_tool):
            seen.update(await run_tool("get_today", {}))
            return ChatResult(status="ok", model="fake", text="네")

    api.env.chat_factory = FakeChat
    try:
        ask = {"messages": [{"role": "user", "text": "오늘 어때?"}]}
        assert (await api.c.post("/v1/coach/chat", json=ask)).status_code == 200
    finally:
        api.env.chat_factory = None
    assert [e["name"] for e in seen["extra_foods"]] == ["테스트 계란말이", "초코과자"]
    assert seen["recorded_eaten"]["kcal"] == pytest.approx(added, abs=1.5)

    # 주간 리포트: 끼니를 다 기록한 오늘은 더 먹은 음식까지 세요
    for m in day["meals"]:
        await api.c.put(f"{url}/meals/{m['id']}", json={"state": "eaten"})
    with_extra = (await api.c.get("/v1/report/weekly")).json()

    # 하나씩 뺄 수 있어요
    cookie = out["extras"][1]["id"]
    r = await api.c.delete(f"{url}/extras/{cookie}")
    assert [e["name"] for e in r.json()["extras"]] == ["테스트 계란말이"]
    assert (await api.c.delete(f"{url}/extras/{cookie}")).status_code == 404
    without = (await api.c.get("/v1/report/weekly")).json()
    assert with_extra["avg_kcal"] - without["avg_kcal"] == pytest.approx(200, abs=1.5)

    # 아직 안 온 날, 식단에 없는 날, 빈 목록은 못 적어요
    later = plan["days"][1]["date"]
    r = await api.c.post(f"{url}/days/{later}/extras", json={"items": items})
    assert r.status_code == 422
    before = (today_kst() - timedelta(days=1)).isoformat()
    r = await api.c.post(f"{url}/days/{before}/extras", json={"items": items})
    assert r.status_code == 404
    r = await api.c.post(f"{url}/days/{day['date']}/extras", json={"items": []})
    assert r.status_code == 422

    # 같은 날 식단을 새로 만들어도 먹은 기록은 남아요
    again = await api.make_plan("days3")
    assert again["id"] != plan["id"]
    assert [e["name"] for e in again["days"][0]["extras"]] == ["테스트 계란말이"]
    left = again["days"][0]["extras"][0]["id"]

    # 다른 사람은 못 지워요
    await api.login("extra2")
    assert (await api.c.delete(f"{url}/extras/{left}")).status_code == 404


async def test_undo_one_tap_record_goes_back_to_log_slot(api, catalog):
    """한 번에 기록하고 되돌리면 다시 비어 있는 "먹고 기록" 끼니가 돼요."""
    await api.login()
    await api.setup_profile()
    start = today_kst().isoformat()
    body = {"period": "days3", "start_date": start, "log_slots": [0]}
    pid = (await api.c.post("/v1/plans", json=body)).json()["plan_id"]
    await api.run_pending()
    before = (await api.c.get(f"/v1/plans/{pid}")).json()["days"]
    url = f"/v1/plans/{pid}/meals/{before[0]['meals'][0]['id']}"
    banana = {"custom_name": "바나나", "kcal": 90}
    r = await api.c.put(url, json={"state": "eaten", "items": [banana]})
    assert r.json()["day"]["meals"][0]["items"][0]["name"] == "바나나"
    r = await api.c.put(url, json={"state": "log", "items": []})
    assert r.status_code == 200 and r.json()["replanned_from"] is None
    assert (await api.c.get(f"/v1/plans/{pid}")).json()["days"] == before
    assert (await api.c.get("/v1/eaten/recent")).json() == []
    # 카드에서 체크를 풀면 planned를 보내요. 이때도 짜 준 끼니가 아니라 빈칸으로 돌아가요
    await api.c.put(url, json={"state": "eaten", "items": [banana]})
    r = await api.c.put(url, json={"state": "planned"})
    assert r.json()["day"]["meals"][0]["state"] == "log"
    assert (await api.c.get(f"/v1/plans/{pid}")).json()["days"] == before
    r = await api.c.put(url, json={"state": "skipped"})
    assert r.json()["replanned_from"] is None  # 안 먹어도 내일부터 다시 짜지 않아요


async def test_feedback_is_saved_and_deleted_with_account(api, db_session, monkeypatch):
    from app.models import Feedback
    from scripts.read_feedback import lines, recent

    await api.login("feedback")
    url = "/v1/me/feedback"
    body = {"kind": "idea", "text": "  아침 도시락도 짜 주세요  ", "platform": "android"}
    assert (await api.c.post(url, json=body)).status_code == 204
    for bad in ({**body, "text": "   "}, {**body, "text": "가" * 1001}, {**body, "kind": "x"}):
        assert (await api.c.post(url, json=bad)).status_code == 422

    mine = [f for f in await recent(db_session, 1) if f.text == "아침 도시락도 짜 주세요"]
    assert len(mine) == 1
    shown = "\n".join(lines(mine))
    assert "이런 게 있으면 좋겠어요 (android)" in shown and str(mine[0].user_id) not in shown

    monkeypatch.setattr("app.api.me.FEEDBACK_PER_DAY", 1)
    r = await api.c.post(url, json=body)
    assert (r.status_code, r.json()["error"]["code"]) == (429, "limit_reached")

    user_id = mine[0].user_id
    assert (await api.c.delete("/v1/me")).status_code == 204
    left = await db_session.scalars(select(Feedback.id).where(Feedback.user_id == user_id))
    assert left.all() == []


async def test_trial_opens_premium_once(api, db_session, monkeypatch):
    """체험권: 카드 없이 7일, 계정당 한 번. 끝나면 무료로 돌아가고 다시 못 써요."""
    me = await api.login("trial")
    await api.setup_profile()
    r = await api.c.get("/v1/me/entitlements")
    assert r.json()["trial_available"] and not r.json()["premium"]
    assert (await api.c.get("/v1/report/weekly")).status_code == 403

    r = await api.c.post("/v1/me/trial")
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["premium"] and body["on_trial"] and not body["trial_available"]
    left = datetime.fromisoformat(body["trial_expires_at"]) - datetime.now(UTC)
    assert timedelta(days=6, hours=23) < left <= timedelta(days=7)
    assert (await api.c.get("/v1/report/weekly")).status_code == 200

    # 스토어에 구독이 없다는 소식이 와도 체험은 그대로예요
    api.rc.state = EntitlementState(False, None, None, None)
    assert (await api.c.post("/v1/me/entitlements/refresh")).json()["on_trial"]

    sub = await db_session.get(Subscription, uuid.UUID(me["user"]["id"]))
    sub.trial_expires_at = datetime.now(UTC) - timedelta(minutes=1)
    await db_session.flush()
    body = (await api.c.get("/v1/me/entitlements")).json()
    assert not body["premium"] and not body["trial_available"]
    r = await api.c.post("/v1/me/trial")
    assert r.status_code == 409 and r.json()["error"]["code"] == "trial_used"
