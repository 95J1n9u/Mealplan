"""재료와 메뉴 검색 (싫어하는 재료 고르기, 먹은 메뉴 고르기, 메뉴 상세)."""

from typing import Annotated

from fastapi import APIRouter, Query, Response
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert

from app.api.deps import SessionDep, UserDep
from app.api.errors import ERROR_RESPONSES, not_found
from app.cook_effort import EASY, HARD, cook_effort
from app.display import food_label
from app.models import Dish as DishRow
from app.models import DishIngredient, DishVideo, Food, FoodAllergen, RecipeStep, VideoReport
from app.schemas.api import (
    DishDetail,
    DishIngredientOut,
    DishOut,
    DishVideoOut,
    FoodOut,
    Nutrition,
    SlotRole,
)

router = APIRouter(tags=["catalog"], responses=ERROR_RESPONSES)

SEARCH_LIMIT = 20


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
