"""이야기: 게시판과 동네 맛집. 글쓴이는 별명으로만 보여줘요 (user_id는 내보내지 않아요)."""

from datetime import UTC, datetime
from typing import Annotated

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy import delete, func, or_, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import IntegrityError

from app.api.deps import SessionDep, UserDep
from app.api.errors import ERROR_RESPONSES, ApiError, not_found, validation_error
from app.community_text import nickname_problem, problem, tidy
from app.config import get_settings
from app.models import (
    CommunityMember,
    Post,
    PostComment,
    PostLike,
    PostReport,
    UserBlock,
)
from app.models.community import SIDO
from app.schemas.community import (
    AdminActionIn,
    BlockOut,
    CommentIn,
    CommentOut,
    MemberIn,
    MemberOut,
    PostDetailOut,
    PostIn,
    PostKind,
    PostOut,
    PostPage,
    ReportedOut,
    ReportIn,
    Target,
)
from app.services import community as svc


def _open() -> None:
    if not get_settings().community_enabled:
        raise ApiError(503, "community_closed", "이야기는 잠시 쉬고 있어요")


router = APIRouter(
    prefix="/community",
    tags=["community"],
    responses=ERROR_RESPONSES,
    dependencies=[Depends(_open)],
)

COMMENTS_SHOWN = 300


# ── 별명 ────────────────────────────────────────────────────────────


@router.get("/me", response_model=MemberOut)
async def my_member(user: UserDep, session: SessionDep) -> MemberOut:
    m = await session.get(CommunityMember, user.id)
    return MemberOut(
        nickname=m.nickname if m else None,
        suggestion=None if m else await svc.suggest_nickname(session),
        suspended=m is not None and m.suspended_at is not None,
        admin=svc.is_admin(user),
        sidos=list(SIDO),
    )


@router.put("/me", response_model=MemberOut)
async def set_nickname(body: MemberIn, user: UserDep, session: SessionDep) -> MemberOut:
    """별명 정하기·바꾸기. 처음 정할 때는 이용 규칙에 동의해야 해요."""
    name = body.nickname.strip()
    if why := nickname_problem(name):
        raise validation_error(why)
    taken = await session.scalar(
        select(CommunityMember.user_id).where(
            func.lower(CommunityMember.nickname) == name.lower(),
            CommunityMember.user_id != user.id,
        )
    )
    if taken is not None:
        raise ApiError(409, "nickname_taken", "다른 분이 쓰고 있는 별명이에요")
    m = await session.get(CommunityMember, user.id)
    if m is None:
        if not body.agreed:
            raise validation_error("이용 규칙에 동의해 주세요")
        session.add(CommunityMember(user_id=user.id, nickname=name))
    else:
        m.nickname = name
    try:
        await session.commit()
    except IntegrityError:  # 같은 순간에 다른 사람이 먼저 골랐어요
        await session.rollback()
        raise ApiError(409, "nickname_taken", "다른 분이 쓰고 있는 별명이에요") from None
    return await my_member(user, session)


# ── 글 ──────────────────────────────────────────────────────────────


def _post_query(user, admin: bool):
    """글 + 별명 + 좋아요·댓글 수 + 내가 좋아요 했는지."""
    likes = (
        select(func.count())
        .select_from(PostLike)
        .where(PostLike.post_id == Post.id)
        .correlate(Post)
        .scalar_subquery()
    )
    comments = (
        select(func.count())
        .select_from(PostComment)
        .where(PostComment.post_id == Post.id, svc.visible(PostComment, user, admin))
        .correlate(Post)
        .scalar_subquery()
    )
    liked = (
        select(PostLike.user_id)
        .where(PostLike.post_id == Post.id, PostLike.user_id == user.id)
        .correlate(Post)
        .exists()
    )
    return (
        select(Post, CommunityMember.nickname, likes, comments, liked)
        .join(CommunityMember, CommunityMember.user_id == Post.user_id)
        .where(svc.visible(Post, user, admin))
    )


def _post_fields(row, user) -> dict:
    p, nickname, likes, comments, liked = row
    return {
        "id": p.id,
        "kind": p.kind,
        "title": p.title,
        "body": p.body,
        "sido": p.sido,
        "area": p.area,
        "menu": p.menu,
        "author": nickname,
        "mine": p.user_id == user.id,
        "created_at": p.created_at,
        "edited": p.edited_at is not None,
        "likes": likes,
        "liked": liked,
        "comments": comments,
        "hidden": p.hidden_at is not None,
    }


def _like_pattern(q: str) -> str:
    escaped = q.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    return f"%{escaped}%"


@router.get("/posts", response_model=PostPage)
async def list_posts(
    user: UserDep,
    session: SessionDep,
    kind: PostKind | None = None,
    sido: Annotated[str | None, Query(max_length=4)] = None,
    q: Annotated[str | None, Query(max_length=30)] = None,
    mine: bool = False,
    before: int | None = None,
    limit: Annotated[int, Query(ge=1, le=50)] = 20,
) -> PostPage:
    """새 글부터. kind가 없으면 모든 글, sido는 동네 맛집의 지역이에요."""
    query = _post_query(user, svc.is_admin(user))
    if kind:
        query = query.where(Post.kind == kind)
    if sido:
        query = query.where(Post.sido == sido)
    if mine:
        query = query.where(Post.user_id == user.id)
    if q and (text := q.strip()):
        like = _like_pattern(text)
        query = query.where(
            or_(*(c.ilike(like) for c in (Post.title, Post.body, Post.area, Post.menu)))
        )
    if before:
        query = query.where(Post.id < before)
    rows = (await session.execute(query.order_by(Post.id.desc()).limit(limit + 1))).all()
    posts = [PostOut(**_post_fields(r, user)) for r in rows[:limit]]
    return PostPage(posts=posts, next_before=posts[-1].id if len(rows) > limit else None)


@router.post("/posts", response_model=PostOut, status_code=201)
async def write_post(body: PostIn, user: UserDep, session: SessionDep) -> PostOut:
    await svc.require_member(session, user)
    values = svc.clean_post(body)
    await svc.check_daily(session, Post, user.id, svc.POSTS_PER_DAY, "글을")
    post = Post(user_id=user.id, **values)
    session.add(post)
    await session.commit()
    return await _one(session, user, post.id)


async def _one(session, user, post_id: int) -> PostOut:
    row = (
        await session.execute(
            _post_query(user, svc.is_admin(user))
            .where(Post.id == post_id)
            .execution_options(populate_existing=True)
        )
    ).first()
    if row is None:
        raise not_found("지워졌거나 볼 수 없는 글이에요")
    return PostOut(**_post_fields(row, user))


@router.get("/posts/{post_id}", response_model=PostDetailOut)
async def read_post(post_id: int, user: UserDep, session: SessionDep) -> PostDetailOut:
    post = await _one(session, user, post_id)
    author_id = await session.scalar(select(Post.user_id).where(Post.id == post_id))
    rows = await session.execute(
        select(PostComment, CommunityMember.nickname)
        .join(CommunityMember, CommunityMember.user_id == PostComment.user_id)
        .where(
            PostComment.post_id == post_id,
            svc.visible(PostComment, user, svc.is_admin(user)),
        )
        .order_by(PostComment.id)
        .limit(COMMENTS_SHOWN)
    )
    comments = [
        CommentOut(
            id=c.id,
            body=c.body,
            author=nickname,
            mine=c.user_id == user.id,
            by_author=c.user_id == author_id,
            created_at=c.created_at,
            hidden=c.hidden_at is not None,
        )
        for c, nickname in rows
    ]
    return PostDetailOut(**post.model_dump(), comment_list=comments)


@router.put("/posts/{post_id}", response_model=PostOut)
async def edit_post(post_id: int, body: PostIn, user: UserDep, session: SessionDep) -> PostOut:
    """내 글 고치기. 운영자가 괜찮다고 한 글도 고치면 다시 신고를 받아요."""
    await svc.require_member(session, user)
    post = await session.get(Post, post_id)
    if post is None or post.user_id != user.id:
        raise not_found("지워졌거나 고칠 수 없는 글이에요")
    for k, v in svc.clean_post(body).items():
        setattr(post, k, v)
    post.edited_at = datetime.now(UTC)
    post.cleared_at = None
    await session.commit()
    return await _one(session, user, post_id)


@router.delete("/posts/{post_id}", status_code=204)
async def delete_post(post_id: int, user: UserDep, session: SessionDep) -> Response:
    post = await session.get(Post, post_id)
    if post is None or post.user_id != user.id:
        raise not_found("이미 지워진 글이에요")
    await session.delete(post)
    await session.commit()
    return Response(status_code=204)


@router.put("/posts/{post_id}/like", response_model=PostOut)
async def like_post(post_id: int, user: UserDep, session: SessionDep) -> PostOut:
    await _one(session, user, post_id)
    await session.execute(
        insert(PostLike).values(post_id=post_id, user_id=user.id).on_conflict_do_nothing()
    )
    await session.commit()
    return await _one(session, user, post_id)


@router.delete("/posts/{post_id}/like", response_model=PostOut)
async def unlike_post(post_id: int, user: UserDep, session: SessionDep) -> PostOut:
    await session.execute(
        delete(PostLike).where(PostLike.post_id == post_id, PostLike.user_id == user.id)
    )
    await session.commit()
    return await _one(session, user, post_id)


# ── 댓글 ────────────────────────────────────────────────────────────


@router.post("/posts/{post_id}/comments", response_model=PostDetailOut, status_code=201)
async def write_comment(
    post_id: int, body: CommentIn, user: UserDep, session: SessionDep
) -> PostDetailOut:
    await svc.require_member(session, user)
    await _one(session, user, post_id)
    text = tidy(body.body)
    if not text:
        raise validation_error("댓글을 적어 주세요")
    if why := problem(text):
        raise validation_error(why)
    await svc.check_daily(session, PostComment, user.id, svc.COMMENTS_PER_DAY, "댓글을")
    session.add(PostComment(post_id=post_id, user_id=user.id, body=text))
    await session.commit()
    return await read_post(post_id, user, session)


@router.delete("/comments/{comment_id}", status_code=204)
async def delete_comment(comment_id: int, user: UserDep, session: SessionDep) -> Response:
    c = await session.get(PostComment, comment_id)
    if c is None or c.user_id != user.id:
        raise not_found("이미 지워진 댓글이에요")
    await session.delete(c)
    await session.commit()
    return Response(status_code=204)


# ── 신고와 차단 ─────────────────────────────────────────────────────


async def _target(session, t: Target) -> Post | PostComment:
    row = await (
        session.get(Post, t.post_id)
        if t.post_id is not None
        else session.get(PostComment, t.comment_id)
    )
    if row is None:
        raise not_found("이미 지워졌어요")
    return row


@router.post("/reports", status_code=204)
async def report(body: ReportIn, user: UserDep, session: SessionDep) -> Response:
    """신고한 글은 나에게 바로 안 보이고, 여러 사람이 신고하면 모두에게 가려져요."""
    target = await _target(session, body)
    if target.user_id == user.id:
        raise validation_error("내 글은 신고할 수 없어요")
    await svc.check_daily(session, PostReport, user.id, svc.REPORTS_PER_DAY, "신고를")
    await session.execute(
        insert(PostReport)
        .values(
            user_id=user.id,
            post_id=body.post_id,
            comment_id=body.comment_id,
            reason=body.reason,
        )
        .on_conflict_do_nothing()
    )
    await svc.hide_if_reported(session, target)
    await session.commit()
    return Response(status_code=204)


@router.get("/blocks", response_model=list[BlockOut])
async def blocks(user: UserDep, session: SessionDep) -> list[BlockOut]:
    names = await session.scalars(
        select(CommunityMember.nickname)
        .join(UserBlock, UserBlock.blocked_id == CommunityMember.user_id)
        .where(UserBlock.user_id == user.id)
        .order_by(UserBlock.created_at.desc())
    )
    return [BlockOut(nickname=n) for n in names]


@router.post("/blocks", status_code=204)
async def block(body: Target, user: UserDep, session: SessionDep) -> Response:
    """그 글(댓글)을 쓴 사람을 차단해요. 그 사람의 글과 댓글이 나에게 안 보여요."""
    target = await _target(session, body)
    if target.user_id == user.id:
        raise validation_error("나는 차단할 수 없어요")
    await session.execute(
        insert(UserBlock)
        .values(user_id=user.id, blocked_id=target.user_id)
        .on_conflict_do_nothing()
    )
    await session.commit()
    return Response(status_code=204)


@router.delete("/blocks/{nickname}", status_code=204)
async def unblock(nickname: str, user: UserDep, session: SessionDep) -> Response:
    who = select(CommunityMember.user_id).where(CommunityMember.nickname == nickname)
    await session.execute(
        delete(UserBlock).where(
            UserBlock.user_id == user.id, UserBlock.blocked_id == who.scalar_subquery()
        )
    )
    await session.commit()
    return Response(status_code=204)


# ── 운영자 ──────────────────────────────────────────────────────────


def _require_admin(user) -> None:
    if not svc.is_admin(user):
        raise ApiError(403, "forbidden", "운영자만 쓸 수 있어요")


@router.get("/admin/reports", response_model=list[ReportedOut])
async def reported(user: UserDep, session: SessionDep) -> list[ReportedOut]:
    """신고받은 글과 댓글 (운영자가 괜찮다고 한 것은 빼고, 새 신고부터)."""
    _require_admin(user)
    out: list[tuple[int, ReportedOut]] = []
    for model, col in ((Post, PostReport.post_id), (PostComment, PostReport.comment_id)):
        rows = await session.execute(
            select(
                model,
                CommunityMember.nickname,
                PostReport.reason,
                func.count(),
                func.max(PostReport.id),
            )
            .join(PostReport, col == model.id)
            .join(CommunityMember, CommunityMember.user_id == model.user_id)
            .where(model.cleared_at.is_(None))
            .group_by(model.id, CommunityMember.nickname, PostReport.reason)
        )
        found: dict[int, tuple[int, ReportedOut]] = {}
        for row, nickname, reason, n, last in rows:
            is_post = model is Post
            prev_last, item = found.get(row.id) or (
                0,
                ReportedOut(
                    post_id=row.id if is_post else row.post_id,
                    comment_id=None if is_post else row.id,
                    author=nickname,
                    title=row.title if is_post else "댓글",
                    body=row.body,
                    reasons={},
                    hidden=row.hidden_at is not None,
                ),
            )
            item.reasons[reason] = n
            found[row.id] = (max(prev_last, last), item)
        out.extend(found.values())
    return [item for _, item in sorted(out, key=lambda x: -x[0])]


@router.post("/admin/actions", status_code=204)
async def act(body: AdminActionIn, user: UserDep, session: SessionDep) -> Response:
    """숨기기 / 괜찮아요(다시 보이기) / 숨기고 글쓰기 막기."""
    _require_admin(user)
    target = await _target(session, body)
    now = datetime.now(UTC)
    if body.action == "keep":
        target.hidden_at = None
        target.cleared_at = now
    else:
        target.hidden_at = target.hidden_at or now
        target.cleared_at = None
    if body.action == "suspend":
        member = await session.get(CommunityMember, target.user_id)
        member.suspended_at = member.suspended_at or now
    await session.commit()
    return Response(status_code=204)
