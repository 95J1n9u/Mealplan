"""이야기(게시판·동네 맛집)의 규칙: 누구에게 무엇이 보이는지, 신고로 숨기기, 하루에 올리는 수.

보이지 않는 글: 숨긴 글(글쓴이와 운영자에게는 보여요), 내가 차단한 사람의 글, 내가 신고한 글.
"""

import random
import uuid
from datetime import UTC, datetime, timedelta

from sqlalchemy import and_, exists, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.errors import ApiError, limit_reached, validation_error
from app.community_text import problem, tidy
from app.config import get_settings
from app.models import CommunityMember, Post, PostComment, PostReport, User, UserBlock
from app.models.community import SIDO
from app.schemas.community import PostIn

# 서로 다른 사람 이만큼이 신고하면 운영자가 보기 전이라도 먼저 가려요
HIDE_AT_REPORTS = 3
POSTS_PER_DAY = 10
COMMENTS_PER_DAY = 60
REPORTS_PER_DAY = 30

_ADJ = ("든든한", "바삭한", "따끈한", "고소한", "새콤한", "포근한", "담백한", "알록달록", "말랑한")
_NOUN = (
    "감자",
    "두부",
    "현미",
    "버섯",
    "호박",
    "당근",
    "달걀",
    "만두",
    "김밥",
    "브로콜리",
    "고구마",
)


def is_admin(user: User) -> bool:
    """운영자 계정인지 (Render 환경변수 ADMIN_KAKAO_IDS, 카카오 회원번호)."""
    ids = {x.strip() for x in get_settings().admin_kakao_ids.split(",") if x.strip()}
    return user.auth_provider == "kakao" and user.provider_sub in ids


async def suggest_nickname(session: AsyncSession) -> str:
    """겹치지 않는 별명을 하나 권해요 (예: 든든한감자12)."""
    for _ in range(5):
        adj, noun = random.choice(_ADJ), random.choice(_NOUN)
        name = f"{adj}{noun}"[:8] + str(random.randint(1, 99))
        if not await session.scalar(select(exists().where(CommunityMember.nickname == name))):
            return name
    return f"이웃{random.randint(1000, 999999)}"


async def require_member(session: AsyncSession, user: User) -> CommunityMember:
    """글을 쓰려면 별명이 있어야 하고, 글쓰기가 막히지 않았어야 해요."""
    m = await session.get(CommunityMember, user.id)
    if m is None:
        raise ApiError(409, "nickname_required", "먼저 별명을 정해 주세요")
    if m.suspended_at is not None:
        raise ApiError(403, "suspended", "이용 규칙을 어겨서 글을 쓸 수 없어요")
    return m


async def check_daily(session: AsyncSession, model, user_id: uuid.UUID, most: int, what: str):
    since = datetime.now(UTC) - timedelta(days=1)
    n = await session.scalar(
        select(func.count())
        .select_from(model)
        .where(model.user_id == user_id, model.created_at >= since)
    )
    if n >= most:
        raise limit_reached(f"오늘은 {what} 많이 올렸어요. 내일 다시 올려 주세요")


def clean_post(body: PostIn) -> dict:
    """올릴 수 있는 글인지 보고 저장할 값으로 바꿔요."""
    values = {
        "kind": body.kind,
        "title": " ".join(body.title.split()),
        "body": tidy(body.body),
        "sido": None,
        "area": None,
        "menu": None,
    }
    if not values["title"]:
        raise validation_error("제목을 적어 주세요")
    if not values["body"]:
        raise validation_error("내용을 적어 주세요")
    if body.kind == "place":
        if body.sido not in SIDO:
            raise validation_error("지역을 골라 주세요")
        values["sido"] = body.sido
        values["area"] = " ".join((body.area or "").split()) or None
        values["menu"] = " ".join((body.menu or "").split()) or None
    if why := problem(values["title"], values["body"], values["area"], values["menu"]):
        raise validation_error(why)
    return values


def visible(model, user: User, admin: bool):
    """이 사람에게 보이는 글(또는 댓글)인지 거르는 조건."""
    target = PostReport.post_id if model is Post else PostReport.comment_id
    others = and_(
        ~exists().where(UserBlock.user_id == user.id, UserBlock.blocked_id == model.user_id),
        ~exists().where(PostReport.user_id == user.id, target == model.id),
    )
    if admin:
        # 운영자는 숨긴 글과 신고한 글도 봐요 (차단은 그대로)
        return or_(
            model.user_id == user.id,
            ~exists().where(UserBlock.user_id == user.id, UserBlock.blocked_id == model.user_id),
        )
    return or_(model.user_id == user.id, and_(model.hidden_at.is_(None), others))


async def hide_if_reported(session: AsyncSession, target: Post | PostComment) -> None:
    """신고한 사람이 HIDE_AT_REPORTS명이 되면 가려요. 운영자가 괜찮다고 한 글은 그대로 둬요."""
    if target.hidden_at is not None or target.cleared_at is not None:
        return
    col = PostReport.post_id if isinstance(target, Post) else PostReport.comment_id
    n = await session.scalar(select(func.count()).select_from(PostReport).where(col == target.id))
    if n >= HIDE_AT_REPORTS:
        target.hidden_at = datetime.now(UTC)
