"""이야기(게시판·동네 맛집) 요청과 응답. 글쓴이는 별명만 내보내요."""

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field, model_validator

PostKind = Literal["talk", "tip", "ask", "place"]
ReportReason = Literal["spam", "abuse", "sexual", "harmful", "privacy", "false", "other"]


class MemberOut(BaseModel):
    nickname: str | None = None
    # 별명을 아직 안 정했을 때 권하는 별명
    suggestion: str | None = None
    suspended: bool = False
    admin: bool = False
    sidos: list[str]


class MemberIn(BaseModel):
    nickname: str = Field(min_length=1, max_length=20)
    agreed: bool = False


class PostIn(BaseModel):
    kind: PostKind
    # 동네 맛집은 가게 이름
    title: str = Field(min_length=1, max_length=40)
    body: str = Field(min_length=1, max_length=1000)
    sido: str | None = Field(None, max_length=4)
    area: str | None = Field(None, max_length=20)
    menu: str | None = Field(None, max_length=30)


class PostOut(BaseModel):
    id: int
    kind: PostKind
    title: str
    body: str
    sido: str | None = None
    area: str | None = None
    menu: str | None = None
    author: str
    mine: bool
    created_at: datetime
    edited: bool = False
    likes: int = 0
    liked: bool = False
    comments: int = 0
    # 신고가 쌓이거나 운영자가 숨긴 글 (글쓴이와 운영자에게만 와요)
    hidden: bool = False


class PostPage(BaseModel):
    posts: list[PostOut]
    # 더 있으면 이 번호를 before로 다시 불러요
    next_before: int | None = None


class CommentIn(BaseModel):
    body: str = Field(min_length=1, max_length=300)


class CommentOut(BaseModel):
    id: int
    body: str
    author: str
    mine: bool
    # 글쓴이가 단 댓글인지
    by_author: bool = False
    created_at: datetime
    hidden: bool = False


class PostDetailOut(PostOut):
    comment_list: list[CommentOut] = []


class Target(BaseModel):
    """글이나 댓글 하나"""

    post_id: int | None = None
    comment_id: int | None = None

    @model_validator(mode="after")
    def _one(self):
        if (self.post_id is None) == (self.comment_id is None):
            raise ValueError("글이나 댓글 하나만 골라 주세요")
        return self


class ReportIn(Target):
    reason: ReportReason


class BlockOut(BaseModel):
    # 차단을 풀 때 쓰는 별명
    nickname: str


class AdminActionIn(Target):
    # hide 숨기기 / keep 괜찮아요(다시 보이기) / suspend 숨기고 글쓴이의 글쓰기 막기
    action: Literal["hide", "keep", "suspend"]


class ReportedOut(BaseModel):
    post_id: int
    comment_id: int | None = None
    author: str
    title: str
    body: str
    reasons: dict[str, int]
    hidden: bool
