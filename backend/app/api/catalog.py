"""재료와 메뉴 검색 (싫어하는 재료 고르기, 먹은 메뉴 고르기, 메뉴 상세)."""

from typing import Annotated

from fastapi import APIRouter, Query, Response
from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert

from app.api.deps import PlanEnvDep, SessionDep, UserDep
from app.api.errors import ERROR_RESPONSES, not_found
from app.cook_effort import EASY, HARD, cook_effort
from app.display import food_label
from app.models import Dish as DishRow
from app.models import (
    DishIngredient,
    DishVideo,
    Food,
    FoodAllergen,
    LogFood,
    RecipeStep,
    VideoReport,
)
from app.schemas.api import (
    DishDetail,
    DishIngredientOut,
    DishOut,
    DishVideoOut,
    EatenSearchOut,
    FoodOut,
    Nutrition,
    SlotRole,
)

router = APIRouter(tags=["catalog"], responses=ERROR_RESPONSES)

SEARCH_LIMIT = 20
# 먹은 메뉴 검색: 무리마다 이만큼 (식약처 자료는 두 배)
EATEN_LIMIT = 10


def _like(q: str) -> str:
    escaped = q.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    return f"%{escaped}%"


def dish_out(r: DishRow) -> DishOut:
    return DishOut(
        id=r.id,
        name=r.name_ko,
        slot_role=r.slot_role or "",
        cuisine=r.cuisine,
        serving_g=r.serving_g,
        per_serving=Nutrition(
            kcal=r.kcal or 0, protein_g=r.protein_g or 0, carb_g=r.carb_g or 0, fat_g=r.fat_g or 0
        ),
    )


@router.get("/foods/search", response_model=list[FoodOut])
async def search_foods(
    _: UserDep, session: SessionDep, q: Annotated[str, Query(min_length=1, max_length=50)]
) -> list[FoodOut]:
    rows = await session.execute(
        select(Food)
        .where(Food.name_ko.ilike(_like(q.strip()), escape="\\"))
        .order_by(Food.name_ko.ilike(f"{q.strip()}%").desc(), Food.name_ko)
        .limit(SEARCH_LIMIT)
    )
    return [
        FoodOut(id=f.id, name=food_label(f.name_ko), aisle_code=f.aisle_code)
        for f in rows.scalars()
    ]


@router.get("/dishes/search", response_model=list[DishOut])
async def search_dishes(
    _: UserDep,
    session: SessionDep,
    q: Annotated[str, Query(max_length=50)] = "",
    role: SlotRole | None = None,
) -> list[DishOut]:
    stmt = select(DishRow).where(DishRow.status == "reviewed")
    if q.strip():
        stmt = stmt.where(DishRow.name_ko.ilike(_like(q.strip()), escape="\\"))
    if role:
        stmt = stmt.where(DishRow.slot_role == role)
    rows = await session.execute(stmt.order_by(DishRow.name_ko).limit(SEARCH_LIMIT))
    return [dish_out(r) for r in rows.scalars()]


@router.get("/main-ingredients", response_model=list[str])
async def main_ingredients(_: UserDep, session: SessionDep, env: PlanEnvDep) -> list[str]:
    """첫날 "냉장고에 있는 주재료" 칩: 우리 메뉴에 많이 쓰는 주재료 이름."""
    from app.services.plans import main_ingredients as pick

    return pick(await env.catalog_loader(session))


@router.get("/eaten/search", response_model=list[EatenSearchOut])
async def search_eaten(
    _: UserDep, session: SessionDep, q: Annotated[str, Query(min_length=1, max_length=50)]
) -> list[EatenSearchOut]:
    """먹은 메뉴 고르기: 우리 메뉴 + 식약처 음식(식당·배달) + 가공식품(편의점)을 한 번에 찾아요.

    가공식품 전체 자료는 나중에 들어올 수 있어요. 없으면 있는 것만 나와요.
    """
    return await eaten_candidates(session, q, EATEN_LIMIT)


async def eaten_candidates(session, q: str, limit: int) -> list[EatenSearchOut]:
    """이름으로 먹은 메뉴 후보를 찾아요. 영양은 우리 메뉴(foods 계산)나 식약처 표 값이에요."""
    like = _like(q.strip())
    out: list[EatenSearchOut] = []
    homes = await session.execute(
        select(DishRow)
        .where(DishRow.status == "reviewed", DishRow.name_ko.ilike(like, escape="\\"))
        .order_by(func.length(DishRow.name_ko), DishRow.name_ko)
        .limit(limit)
    )
    for r in homes.scalars():
        d = dish_out(r)
        out.append(
            EatenSearchOut(
                group="home",
                dish_id=r.id,
                name=d.name,
                per_serving=d.per_serving,
                serving_g=d.serving_g,
            )
        )
    logs = await session.execute(
        select(LogFood)
        .where(LogFood.name_ko.ilike(like, escape="\\"), LogFood.kcal.is_not(None))
        .order_by(func.length(LogFood.name_ko), LogFood.name_ko)
        .limit(limit * 2)
    )
    for f in logs.scalars():
        grams = f.serving_g or f.package_g or 100.0
        k = grams / 100.0
        out.append(
            EatenSearchOut(
                group="processed" if f.kind == "processed" else "dish",
                name=f.name_ko,
                maker=f.maker,
                serving_g=grams,
                per_serving=Nutrition(
                    kcal=round((f.kcal or 0) * k, 1),
                    protein_g=round((f.protein or 0) * k, 1),
                    carb_g=round((f.carb or 0) * k, 1),
                    fat_g=round((f.fat or 0) * k, 1),
                ),
            )
        )
    return out


@router.get("/dishes/{dish_id}", response_model=DishDetail)
async def get_dish(dish_id: int, _: UserDep, session: SessionDep) -> DishDetail:
    r = await session.get(DishRow, dish_id)
    if r is None or r.status != "reviewed":
        raise not_found("메뉴를 찾을 수 없어요")
    ings = await session.execute(
        select(DishIngredient, Food)
        .join(Food, Food.id == DishIngredient.food_id)
        .where(DishIngredient.dish_id == dish_id)
        .order_by(DishIngredient.grams_per_serving.desc())
    )
    allergens = await session.execute(
        select(FoodAllergen.allergen_code)
        .join(DishIngredient, DishIngredient.food_id == FoodAllergen.food_id)
        .where(DishIngredient.dish_id == dish_id)
        .distinct()
    )
    ings = ings.all()
    steps = list(
        await session.scalars(
            select(RecipeStep.text)
            .where(RecipeStep.dish_id == dish_id)
            .order_by(RecipeStep.step_no)
        )
    )
    level = cook_effort(
        r.name_ko,
        buy_count=len({food_label(f.name_ko) for _, f in ings if not f.is_pantry}),
        steps=steps,
        prep_minutes=r.prep_minutes,
        tags=r.tags or [],
    )
    base = dish_out(r)
    video = await session.get(DishVideo, dish_id)
    return DishDetail(
        video=DishVideoOut(
            youtube_id=video.youtube_id, title=video.title or "", channel=video.channel or ""
        )
        if video is not None and video.status == "ok" and video.youtube_id
        else None,
        steps=[t for t in (" ".join(x.split()) for x in steps) if t],
        prep_minutes=r.prep_minutes,
        effort="easy" if level == EASY else "hard" if level == HARD else "normal",
        **base.model_dump(),
        allergens=sorted(a[0] for a in allergens),
        ingredients=[
            DishIngredientOut(
                food_id=f.id,
                name=food_label(f.name_ko),
                grams=round(i.grams_per_serving, 1),
                eaten=i.in_nutrition,
            )
            for i, f in ings
        ],
    )


@router.post("/dishes/{dish_id}/video/report", status_code=204)
async def report_video(dish_id: int, user: UserDep, session: SessionDep) -> Response:
    """영상이 이상하다는 신고. 자동으로 고른 영상이면 바로 내리고, 다음 찾기 때 다른 영상을 골라요.

    사람이 고른 영상(manual)은 신고만 남기고 그대로 둬요.
    """
    video = await session.get(DishVideo, dish_id)
    if video is None or video.status != "ok" or not video.youtube_id:
        raise not_found("영상을 찾을 수 없어요")
    await session.execute(
        insert(VideoReport)
        .values(dish_id=dish_id, youtube_id=video.youtube_id, user_id=user.id)
        .on_conflict_do_nothing()
    )
    if video.source == "auto":
        video.status = "reported"
        video.rejected_ids = sorted({*(video.rejected_ids or []), video.youtube_id})
    await session.commit()
    return Response(status_code=204)
