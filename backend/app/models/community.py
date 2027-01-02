"""이야기(게시판·동네 맛집): 별명, 글, 댓글, 좋아요, 신고, 차단.

사진은 받지 않아요. 탈퇴하면 글과 댓글이 모두 같이 지워져요.
글쓴이를 가리킬 때 API는 별명만 내보내고 user_id는 내보내지 않아요.
"""

import uuid
from datetime import datetime

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    UniqueConstraint,
    Uuid,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base, created_at_column, in_values

# 자유 / 요리 팁 / 질문 / 동네 맛집
POST_KINDS = ("talk", "tip", "ask", "place")
# 광고 / 욕설·비방 / 음란 / 몸을 해치는 정보 / 개인정보 / 사실과 다름 / 기타
REPORT_REASONS = ("spam", "abuse", "sexual", "harmful", "privacy", "false", "other")
# 동네 맛집의 지역 (시·도). 그 아래 동네는 글쓴이가 직접 적어요.
SIDO = (
    "서울", "경기", "인천", "부산", "대구", "광주", "대전", "울산", "세종",
    "강원", "충북", "충남", "전북", "전남", "경북", "경남", "제주",
)  # fmt: skip


class CommunityMember(Base):
    """이야기에서 쓰는 별명. 별명을 정할 때 이용 규칙에 동의해요."""

    __tablename__ = "community_members"

    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    nickname: Mapped[str] = mapped_column(String(10), unique=True)
    rules_agreed_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    # 운영자가 글쓰기를 막은 때
    suspended_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class Post(Base):
    """글 하나. 동네 맛집(place)은 title이 가게 이름이고 지역·동네·추천 메뉴가 더 있어요."""

    __tablename__ = "posts"
    __table_args__ = (
        CheckConstraint(in_values("kind", POST_KINDS), name="kind"),
        Index("ix_posts_kind_id", "kind", "id"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("community_members.user_id", ondelete="CASCADE"), index=True
    )
    kind: Mapped[str] = mapped_column(String(8))
    title: Mapped[str] = mapped_column(String(40))
    body: Mapped[str] = mapped_column(String(1000))
    sido: Mapped[str | None] = mapped_column(String(4))
    area: Mapped[str | None] = mapped_column(String(20))
    menu: Mapped[str | None] = mapped_column(String(30))
    created_at: Mapped[datetime] = created_at_column()
    edited_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # 신고가 쌓이거나 운영자가 숨긴 때. 글쓴이에게만 보여요.
    hidden_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # 운영자가 신고를 보고 괜찮다고 한 때. 그 뒤로는 신고만으로 숨기지 않아요.
    cleared_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class PostComment(Base):
    __tablename__ = "post_comments"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    post_id: Mapped[int] = mapped_column(ForeignKey("posts.id", ondelete="CASCADE"), index=True)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("community_members.user_id", ondelete="CASCADE"), index=True
    )
    body: Mapped[str] = mapped_column(String(300))
    created_at: Mapped[datetime] = created_at_column()
    hidden_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    cleared_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class PostLike(Base):
    __tablename__ = "post_likes"

    post_id: Mapped[int] = mapped_column(
        ForeignKey("posts.id", ondelete="CASCADE"), primary_key=True
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), primary_key=True, index=True
    )


class PostReport(Base):
    """글이나 댓글 신고. 한 사람이 같은 글을 여러 번 신고해도 한 번만 세요."""

    __tablename__ = "post_reports"
    __table_args__ = (
        CheckConstraint("(post_id IS NULL) <> (comment_id IS NULL)", name="one_target"),
        CheckConstraint(in_values("reason", REPORT_REASONS), name="reason"),
        UniqueConstraint("user_id", "post_id", name="uq_post_reports_user_post"),
        UniqueConstraint("user_id", "comment_id", name="uq_post_reports_user_comment"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    post_id: Mapped[int | None] = mapped_column(
        ForeignKey("posts.id", ondelete="CASCADE"), index=True
    )
    comment_id: Mapped[int | None] = mapped_column(
        ForeignKey("post_comments.id", ondelete="CASCADE"), index=True
    )
    reason: Mapped[str] = mapped_column(String(16))
    created_at: Mapped[datetime] = created_at_column()


class UserBlock(Base):
    """차단: user_id에게 blocked_id의 글과 댓글을 보여주지 않아요."""

    __tablename__ = "user_blocks"

    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    blocked_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    created_at: Mapped[datetime] = created_at_column()
