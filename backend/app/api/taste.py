"""입맛: 가입할 때 선호 메뉴 3단계 고르기와 저장. AI 없이 서버 계산으로 해요 (planner/taste.py)."""

import asyncio
import random
from datetime import date

from fastapi import APIRouter

from app.api.deps import PlanEnvDep, SessionDep, UserDep
from app.api.errors import ERROR_RESPONSES, ApiError
from app.models import Profile
from app.planner.candidates import filter_candidates
from app.planner.taste import (
    SUMMARY_ORDER,
    build_taste,
    feature_label,
    features,
    first_round,
    onboarding_scores,
    second_round,
    summary,
)
from app.planner.types import Dish, Targets
from app.planner.week import plan_days
from app.schemas.api import (
    Nutrition,
    TasteDishOut,
    TasteIn,
    TastePreviewItem,
    TastePreviewMeal,
    TastePreviewOut,
    TasteRoundIn,
    TasteRoundOut,
    TasteSummaryOut,
)
from app.services import taste as taste_svc
from app.services.dislikes import expand_dislikes

router = APIRouter(tags=["taste"], responses=ERROR_RESPONSES)

HINT_FEATURES = 2
# 예시 하루 식단의 날짜 (날짜는 식단 내용에 영향이 없어요)
PREVIEW_DATE = date(2027, 1, 4)


def _hint(d: Dish) -> str:
    fs = sorted(features(d), key=lambda f: (SUMMARY_ORDER.get(f.split(":")[0], 9), f))
    return " · ".join(feature_label(f) for f in fs[:HINT_FEATURES])


def _dish_out(d: Dish) -> TasteDishOut:
    return TasteDishOut(
        id=d.id, name=d.name, slot_role=d.slot_role, cuisine=d.cuisine, hint=_hint(d)
    )


async def _candidates(session, env, profile: Profile | None) -> list[Dish]:
    """알레르기·싫어하는 재료가 든 메뉴와 낯선 메뉴는 보여 주지 않아요."""
    catalog = await env.catalog_loader(session)
    return filter_candidates(
        catalog,
        allergens=profile.allergen_codes if profile else (),
        dislike_food_ids=await expand_dislikes(
            session, profile.dislike_food_ids if profile else ()
        ),
        familiar_only=True,
    )


@router.get("/taste/round1", response_model=TasteRoundOut)
async def round1(user: UserDep, session: SessionDep, env: PlanEnvDep) -> TasteRoundOut:
    profile = await session.get(Profile, user.id)
    cands = await _candidates(session, env, profile)
    return TasteRoundOut(dishes=[_dish_out(d) for d in first_round(cands, random.Random())])


@router.post("/taste/round2", response_model=TasteRoundOut)
async def round2(
    body: TasteRoundIn, user: UserDep, session: SessionDep, env: PlanEnvDep
) -> TasteRoundOut:
    profile = await session.get(Profile, user.id)
    cands = await _candidates(session, env, profile)
    picked = second_round(cands, body.liked, body.disliked, body.shown, random.Random())
    return TasteRoundOut(dishes=[_dish_out(d) for d in picked])


@router.post("/taste/preview", response_model=TastePreviewOut)
async def preview(
    body: TasteIn, user: UserDep, session: SessionDep, env: PlanEnvDep
) -> TastePreviewOut:
    """3단계: 고른 입맛 요약과 하루 식단 예시. 저장하지 않아요."""
    profile = await session.get(Profile, user.id)
    if profile is None:
        raise ApiError(409, "profile_required", "먼저 목표를 입력해 주세요")
    catalog = await env.catalog_loader(session)
    taste = build_taste(onboarding_scores(body.liked, body.disliked), catalog)
    cands = filter_candidates(
        catalog,
        allergens=profile.allergen_codes,
        dislike_food_ids=await expand_dislikes(session, profile.dislike_food_ids),
        cuisines=profile.cuisines,
        familiar_only=True,
    )
    targets = Targets(profile.kcal, profile.protein_g, profile.carb_g, profile.fat_g)
    week = await asyncio.to_thread(
        plan_days,
        cands,
        targets,
        profile.meals_per_day,
        PREVIEW_DATE,
        random.randrange(1 << 30),
        days=1,
        goal=profile.goal_type,
        taste=taste,
    )
    day = week.days[0]
    s = summary(taste)
    m = day.macros
    return TastePreviewOut(
        likes=s.likes,
        dislikes=s.dislikes,
        count=len(taste.dish_scores),
        meals=[
            TastePreviewMeal(
                label=meal.label,
                items=[
                    TastePreviewItem(
                        name=i.dish.name,
                        grams=round(i.dish.serving_g * i.portion) if i.dish.serving_g else None,
                    )
                    for i in meal.items
                ],
            )
            for meal in day.meals
        ],
        totals=Nutrition(kcal=m.kcal, protein_g=m.protein, carb_g=m.carb, fat_g=m.fat),
    )


@router.get("/me/taste", response_model=TasteSummaryOut)
async def get_taste(user: UserDep, session: SessionDep, env: PlanEnvDep) -> TasteSummaryOut:
    scores = await taste_svc.load_scores(session, user.id)
    s = summary(build_taste(scores, await env.catalog_loader(session)))
    return TasteSummaryOut(likes=s.likes, dislikes=s.dislikes, count=len(scores))


@router.put("/me/taste", response_model=TasteSummaryOut)
async def put_taste(
    body: TasteIn, user: UserDep, session: SessionDep, env: PlanEnvDep
) -> TasteSummaryOut:
    """고른 좋아요·별로를 저장해요. 다음에 만드는 식단부터 반영돼요."""
    catalog = await env.catalog_loader(session)
    known = {d.id for d in catalog}
    liked = [i for i in body.liked if i in known]
    disliked = [i for i in body.disliked if i in known and i not in set(liked)]
    await taste_svc.save_onboarding(session, user.id, liked, disliked)
    await session.commit()
    return await get_taste(user, session, env)
