"""재료와 메뉴 검색 (싫어하는 재료 고르기, 먹은 메뉴 고르기, 메뉴 상세)."""

from typing import Annotated

from fastapi import APIRouter, Query, Response
from sqlalchemy import Text, and_, case, func, or_, select
from sqlalchemy.dialects.postgresql import ARRAY, insert
from sqlalchemy.orm import aliased

from app.api.deps import PlanEnvDep, SessionDep, UserDep
from app.api.errors import ERROR_RESPONSES, not_found
from app.cook_effort import EASY, HARD, cook_effort
from app.display import food_label
from app.eat_out import EatOutMenu, eat_out_menus, find_eat_out, is_canteen, serving_grams
from app.food_groups import dislikes_menu, search_choices
from app.kitchen_units import kitchen_unit
from app.models import Dish as DishRow
from app.models import (
    DishIngredient,
    DishVideo,
    Food,
    FoodAllergen,
    FoodUnit,
    LogFood,
    Profile,
    RecipeStep,
    VideoReport,
)
from app.name_index import grams_ready
from app.name_search import name_grams, norm_name, typing_forms
from app.schemas.api import (
    DishDetail,
    DishIngredientOut,
    DishOut,
    DishVideoOut,
    EatenSearchOut,
    EatOutOut,
    FoodOut,
    Nutrition,
    RecentItemOut,
    RecentMealOut,
    SlotRole,
)
from app.services.dislikes import aisles_of, food_names

router = APIRouter(tags=["catalog"], responses=ERROR_RESPONSES)

SEARCH_LIMIT = 20
# 먹은 메뉴 검색: 무리마다 이만큼 (식약처 자료는 두 배)
EATEN_LIMIT = 10


# 먹은 메뉴 찾기에서 같은 음식의 다른 이름 (사진 AI·사용자가 쓰는 말 → 우리 메뉴·식약처 이름)
EATEN_ALIASES: dict[str, tuple[str, ...]] = {
    "돈카츠": ("돈가스", "돈까스"),
    "돈까스": ("돈가스",),
    "돈가츠": ("돈가스", "돈까스"),
    "카츠": ("가스", "까스"),
    "라멘": ("라면",),
    "김치": ("배추김치", "깍두기"),
    "짜장면": ("자장면",),
    "자장면": ("짜장면",),
    # 식당 반찬·쌈 (식약처 음식 표에 없어서 재료 이름으로 찾아요)
    "쌈채소": ("상추", "깻잎"),
    "상추쌈": ("상추",),
    "쌈": ("상추",),
    "편육": ("수육",),
    "구운 생선": ("생선구이",),
    # 식당 김은 대개 맛김(조미김). DB에는 맛김이라는 이름이 없어서 조미김으로 찾아요
    "김": ("조미김", "구운김", "재래김", "도시락김"),
    "맛김": ("조미김", "도시락김", "구운김"),
    "편의점도시락": ("도시락",),
    "편의점 도시락": ("도시락",),
}
# 이 이름은 재료(생것)를 먼저 보여줘요: 식당에서 쌈으로 나오는 생채소
RAW_FIRST = {
    "쌈채소",
    "상추쌈",
    "쌈",
    "상추",
    "깻잎",
    "생채소",
    "마늘",
    "고추",
    "풋고추",
    "청양고추",
}
# 재료 표 이름 (앞부분). 없으면 찾는 이름 그대로 "이름_"으로 시작하는 것
RAW_NAMES = {
    "깻잎": "들깨_잎",
    "마늘": "마늘_구근",
    "고추": "고추_풋고추",
    "풋고추": "고추_풋고추",
    "청양고추": "고추_청양고추",
}
# 한 접시 양이 50g보다 훨씬 적은 것 (생마늘·고추 몇 쪽)
RAW_SERVING_SMALL = {"마늘": 10.0, "고추": 15.0, "풋고추": 15.0, "청양고추": 10.0}
# 메뉴·식약처 음식 표에 없을 때 재료(foods, 생것)로 찾을 때의 1인분 (쌈채소·생채소 한 접시)
RAW_SERVING_G = 50.0


def eaten_terms(q: str) -> list[str]:
    """찾을 이름들: 그대로 + 다른 이름 (부분 바꾸기도: 치즈돈카츠 → 치즈돈가스). 띄어쓰기는 빼요."""
    q = " ".join(q.split())
    out = [q]
    for k, alts in EATEN_ALIASES.items():
        if q == k:
            out += list(alts)
        elif k in q and len(k) >= 2:
            out += [q.replace(k, a) for a in alts]
    return list(dict.fromkeys(t for t in map(norm_name, out) if t))


def _rank(name: str, terms: list[str]) -> tuple[int, int]:
    """같은 이름 → 끝이 같은 이름(김치 → 배추김치) → 앞이 같은 이름 → 들어 있는 이름.

    같은 단계면 짧은 이름 먼저.
    """
    name = norm_name(name)
    best = 3
    for t in terms:
        if name == t:
            best = 0
        elif name.endswith(t):
            best = min(best, 1)
        elif name.startswith(t):
            best = min(best, 2)
    return best, len(name)


def _fits(name: str, terms: list[str]) -> bool:
    """한 글자 이름(김)은 같거나 끝이 같은 이름만 (김 → 구운김 O, 김밥·김치 X)."""
    name = norm_name(name)
    for t in terms:
        if len(t) >= 2 and t in name:
            return True
        if len(t) == 1 and (name == t or name.endswith(t)):
            return True
    return False


def _term_pos(name: str, terms: list[str]) -> int:
    """이름이 몇 번째 찾는 이름에 걸렸는지 (앞에 둔 다른 이름을 먼저: 김 → 조미김, 구운김)."""
    name = norm_name(name)
    exact = next((i for i, t in enumerate(terms) if t == name), None)
    if exact is not None:
        return exact
    return next((i for i, t in enumerate(terms) if t in name), len(terms))


def _norm_sql(col):
    """norm_name의 SQL판."""
    return func.replace(func.lower(col), " ", "")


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
    for form in typing_forms(q):
        rows = await session.scalars(
            select(Food)
            .where(Food.name_ko.ilike(_like(form), escape="\\"))
            .order_by(Food.name_ko.istartswith(form, autoescape=True).desc(), Food.name_ko)
            .limit(SEARCH_LIMIT)
        )
        if found := rows.all():
            return [
                FoodOut(id=f.id, name=food_label(f.name_ko), aisle_code=f.aisle_code) for f in found
            ]
    return []


@router.get("/foods/dislike-search", response_model=list[FoodOut])
async def search_dislikes(
    _: UserDep, session: SessionDep, q: Annotated[str, Query(min_length=1, max_length=50)]
) -> list[FoodOut]:
    """싫어하는 재료 찾기: 품종마다가 아니라 재료마다 한 줄 (app/food_groups.py)."""
    names = await food_names(session)
    used = dict(
        (
            await session.execute(
                select(DishIngredient.food_id, func.count(DishIngredient.dish_id.distinct()))
                .join(DishRow, DishRow.id == DishIngredient.dish_id)
                .where(DishRow.status == "reviewed")
                .group_by(DishIngredient.food_id)
            )
        ).all()
    )
    for form in typing_forms(q):
        if found := search_choices(form, names, used, SEARCH_LIMIT):
            aisles = await aisles_of(session, [c.id for c in found])
            return [FoodOut(id=c.id, name=c.name, aisle_code=aisles[c.id]) for c in found]
    return []


@router.get("/dishes/search", response_model=list[DishOut])
async def search_dishes(
    _: UserDep,
    session: SessionDep,
    q: Annotated[str, Query(max_length=50)] = "",
    role: SlotRole | None = None,
) -> list[DishOut]:
    stmt = select(DishRow).where(DishRow.status == "reviewed")
    if role:
        stmt = stmt.where(DishRow.slot_role == role)
    stmt = stmt.order_by(DishRow.name_ko).limit(SEARCH_LIMIT)
    if not q.strip():
        return [dish_out(r) for r in await session.scalars(stmt)]
    for form in typing_forms(q):
        like = _norm_sql(DishRow.name_ko).like(_like(norm_name(form)), escape="\\")
        if found := (await session.scalars(stmt.where(like))).all():
            return [dish_out(r) for r in found]
    return []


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
    for form in typing_forms(q):
        if found := await eaten_candidates(session, form, EATEN_LIMIT):
            return found
    return []


@router.get("/eaten/recent", response_model=list[RecentMealOut])
async def recent_eaten(
    user: UserDep,
    session: SessionDep,
    label: Annotated[str | None, Query(max_length=16)] = None,
) -> list[RecentMealOut]:
    """최근에 먹은 끼니: 찾지 않고 한 번에 다시 기록해요. label은 지금 적는 끼니 이름."""
    from app.services.plans import recent_meals

    return [
        RecentMealOut(
            slot_label=meal.slot_label,
            date=meal.date,
            items=[
                RecentItemOut(
                    dish_id=i.dish_id,
                    name=name,
                    portion=i.portion,
                    nutrition=Nutrition(
                        kcal=i.kcal, protein_g=i.protein_g, carb_g=i.carb_g, fat_g=i.fat_g
                    ),
                )
                for i, name in meal.items
            ],
        )
        for meal in await recent_meals(session, user.id, label)
    ]


def _log_match(log_name, term: str, indexed: bool):
    """식약처 표에서 이름에 term이 든 줄. 한 글자(김)는 그 글자로 끝나는 이름만."""
    like = log_name.like(_like(term)[: -1 if len(term) == 1 else None], escape="\\")
    if not indexed:
        return like
    grams = func.name_grams(LogFood.name_ko, type_=ARRAY(Text))
    return and_(grams.contains(name_grams(term)), like)


async def eaten_candidates(session, q: str, limit: int) -> list[EatenSearchOut]:
    """이름으로 먹은 메뉴 후보를 찾아요. 영양은 우리 메뉴(foods 계산)나 식약처 표 값이에요."""
    terms = eaten_terms(q)
    if not terms:
        return []
    out: list[EatenSearchOut] = []
    home_name = _norm_sql(DishRow.name_ko)
    homes = await session.execute(
        select(DishRow)
        .where(
            DishRow.status == "reviewed",
            or_(*(home_name.like(_like(t), escape="\\") for t in terms)),
        )
        .order_by(
            case((home_name.in_(terms), 0), else_=1), func.length(DishRow.name_ko), DishRow.name_ko
        )
        .limit(limit * 5)
    )
    rows = sorted(
        (r for r in homes.scalars() if _fits(r.name_ko, terms)),
        key=lambda r: (_rank(r.name_ko, terms)[0], _term_pos(r.name_ko, terms), len(r.name_ko)),
    )
    # 이름이 같은 메뉴(재료만 조금 다른 것)는 하나만 보여줘요
    for r in list({norm_name(r.name_ko): r for r in reversed(rows)}.values())[::-1][:limit]:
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
    # 음식(dish)과 제품(processed)을 따로 앞에서 끊어요: 이름이 같은 제품이 많으면(콜라, 우유)
    # 식당 음식이 밀려서 안 나와요
    log_name = _norm_sql(LogFood.name_ko)
    indexed = await grams_ready(session)
    found = (
        select(
            LogFood,
            func.row_number()
            .over(
                partition_by=LogFood.kind,
                order_by=(
                    case((log_name.in_(terms), 0), else_=1),
                    # 급식 조사 줄은 뒤로 (한 접시가 아주 작고 묽어요)
                    case(
                        (and_(LogFood.kind == "dish", LogFood.code.op("~")("^D[567]")), 1), else_=0
                    ),
                    func.length(LogFood.name_ko),
                    LogFood.name_ko,
                    LogFood.id,
                ),
            )
            .label("no"),
        )
        .where(
            or_(*(_log_match(log_name, t, indexed) for t in terms)),
            LogFood.kcal.is_not(None),
        )
        .subquery()
    )
    log = aliased(LogFood, found)
    logs = await session.execute(select(log).where(found.c.no <= limit * 5))
    # 식약처 표에는 같은 이름이 여러 줄이에요 (조사마다).
    # 음식은 이름마다 하나, 가공식품은 회사마다 하나만 보여줘요
    eat_out = await eat_out_candidates(session, find_eat_out(terms, limit))
    out += eat_out
    seen: set[tuple[str, str | None]] = {(e.name, None) for e in eat_out}
    picked = []
    # 같은 단계면 식당 음식(dish)을 회사 제품(processed)보다 먼저 보여줘요
    for f in sorted(
        (f for f in logs.scalars() if _fits(f.name_ko, terms)),
        key=lambda f: (
            _rank(f.name_ko, terms)[0],
            f.kind == "processed",
            _term_pos(f.name_ko, terms),
            len(f.name_ko),
            f.kind == "dish" and is_canteen(f.code),
            f.id,
        ),
    ):
        key = (f.name_ko, f.maker if f.kind == "processed" else None)
        if key not in seen:
            seen.add(key)
            picked.append(f)
    for f in picked[: limit * 2]:
        out.append(_log_out(f, f.name_ko.replace("_", " "), serving_grams(f)))
    if not out or q.strip() in RAW_FIRST:
        out = await _raw_candidates(session, terms, limit) + out
    return out


def _log_out(f: LogFood, name: str, grams: float) -> EatenSearchOut:
    """식약처 표 한 줄 × 무게. 영양은 언제나 표의 100g당 값으로 계산해요."""
    k = grams / 100.0
    return EatenSearchOut(
        group="processed" if f.kind == "processed" else "dish",
        name=name,
        maker=f.maker,
        serving_g=grams,
        per_serving=Nutrition(
            kcal=round((f.kcal or 0) * k, 1),
            protein_g=round((f.protein or 0) * k, 1),
            carb_g=round((f.carb or 0) * k, 1),
            fat_g=round((f.fat or 0) * k, 1),
        ),
    )


@router.get("/eat-out", response_model=list[EatOutOut])
async def eat_out_list(user: UserDep, session: SessionDep) -> list[EatOutOut]:
    """외식 메뉴 룰렛에 넣을 메뉴. 프로필의 알레르기와 싫어하는 재료가 든 메뉴는 빼요.

    영양은 log_foods 값이라 가게마다 다른 어림값이에요. 알레르기도 가게마다 달라서
    앱에서 먹기 전에 가게에 확인하라고 함께 알려 줘요.
    """
    p = await session.get(Profile, user.id)
    allergens = set(p.allergen_codes) if p else set()
    dislikes = list(p.dislike_food_ids) if p else []
    names = await food_names(session) if dislikes else {}
    menus = {
        m.name: m
        for m in eat_out_menus()
        # 재료를 안 적은 것(공기밥)은 메뉴가 아니에요
        if m.foods
        and not (m.allergens & allergens)
        and not dislikes_menu(dislikes, names, m.name, m.foods)
    }
    return [
        EatOutOut(
            name=c.name,
            category=menus[c.name].category,
            serving_g=c.serving_g,
            per_serving=c.per_serving,
        )
        for c in await eat_out_candidates(session, list(menus.values()))
    ]


async def eat_out_candidates(session, menus: list[EatOutMenu]) -> list[EatenSearchOut]:
    """식당 1인분으로 맞춰 둔 메뉴 (app/eat_out.py). 표에 없는 코드는 빼요."""
    if not menus:
        return []
    rows = await session.scalars(
        select(LogFood).where(
            LogFood.code.in_([m.log_code for m in menus]), LogFood.kcal.is_not(None)
        )
    )
    by_code = {f.code: f for f in rows}
    return [_log_out(by_code[m.log_code], m.name, m.grams) for m in menus if m.log_code in by_code]


async def _raw_candidates(session, terms: list[str], limit: int) -> list[EatenSearchOut]:
    """쌈채소·생채소처럼 완성 음식이 아닌 것: 재료 표(foods)의 생것을 반찬 한 접시로 보여줘요."""
    out: list[EatenSearchOut] = []
    for t in terms:
        prefix = RAW_NAMES.get(t, t)
        rows = await session.execute(
            select(Food)
            .where(
                Food.name_ko.ilike(_like(prefix + "_")[1:], escape="\\"),
                Food.name_ko.ilike("%생것%"),
                Food.kcal_100g.is_not(None),
            )
            .order_by(func.length(Food.name_ko))
            .limit(1)
        )
        f = rows.scalars().first()
        if f is None or any(o.name == t for o in out):
            continue
        grams = RAW_SERVING_SMALL.get(t, RAW_SERVING_G)
        k = grams / 100.0
        out.append(
            EatenSearchOut(
                group="dish",
                # 품종 이름(상추_아담 …)은 빼고 찾는 이름으로 보여줘요
                name=t if t in RAW_NAMES else food_label(f.name_ko).split(" (")[0],
                serving_g=grams,
                per_serving=Nutrition(
                    kcal=round((f.kcal_100g or 0) * k, 1),
                    protein_g=round((f.protein_100g or 0) * k, 1),
                    carb_g=round((f.carb_100g or 0) * k, 1),
                    fat_g=round((f.fat_100g or 0) * k, 1),
                ),
            )
        )
    return out[:limit]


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
    one_g_rows = await session.execute(
        select(FoodUnit.food_id, FoodUnit.grams).where(
            FoodUnit.unit == "개", FoodUnit.food_id.in_([f.id for _, f in ings])
        )
    )
    one_g = {food_id: grams for food_id, grams in one_g_rows}
    units = {f.id: kitchen_unit(f.name_ko, one_g.get(f.id)) for _, f in ings}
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
                unit=units[f.id][0] if units[f.id] else None,
                unit_g=units[f.id][1] if units[f.id] else None,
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
