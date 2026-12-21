"""메뉴마다 붙이는 유튜브 요리 영상 (CLAUDE.md 규칙 7: 사진 대신 영상 1개).

영상은 서버가 매일 자동으로 찾아 붙여요 (app/services/videos.py). 사람이 고른 영상(source=manual)은
자동으로 바꾸지 않아요. 영상 파일이나 썸네일은 저장하지 않고 유튜브 영상 id만 둬요.
"""

import uuid
from datetime import datetime

from sqlalchemy import (
    ARRAY,
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Integer,
    String,
    Uuid,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base, in_values

VIDEO_SOURCES = ("auto", "manual")
# ok: 보여줘요, none: 찾았지만 맞는 영상이 없어요(나중에 다시 찾아요),
# reported: 이상하다는 신고로 다음에 다시 찾아요, gone: 지워졌거나 비공개라 다시 찾아요
VIDEO_STATUSES = ("ok", "none", "reported", "gone")


class DishVideo(Base):
    __tablename__ = "dish_videos"
    __table_args__ = (
        CheckConstraint(in_values("source", VIDEO_SOURCES), name="source"),
        CheckConstraint(in_values("status", VIDEO_STATUSES), name="status"),
    )

    dish_id: Mapped[int] = mapped_column(
        ForeignKey("dishes.id", ondelete="CASCADE"), primary_key=True
    )
    youtube_id: Mapped[str | None] = mapped_column(String(16))
    title: Mapped[str | None] = mapped_column(String(300))
    channel: Mapped[str | None] = mapped_column(String(200))
    duration_s: Mapped[int | None] = mapped_column(Integer)
    view_count: Mapped[int | None] = mapped_column(BigInteger)
    source: Mapped[str] = mapped_column(String(8), server_default="auto")
    status: Mapped[str] = mapped_column(String(10), server_default="ok")
    # 검색 열쇠 (app/videos/keys.video_key). 같은 열쇠의 메뉴는 한 번 찾은 결과를 같이 써요
    search_key: Mapped[str | None] = mapped_column(String(60))
    # 신고됐거나 사라진 영상. 다시 찾을 때 고르지 않아요.
    rejected_ids: Mapped[list[str]] = mapped_column(ARRAY(String), server_default=text("'{}'"))
    searched_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    checked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class VideoReport(Base):
    """ "영상이 이상해요" 신고. 한 사람이 같은 영상을 여러 번 신고해도 한 번으로 세요."""

    __tablename__ = "video_reports"

    dish_id: Mapped[int] = mapped_column(
        ForeignKey("dishes.id", ondelete="CASCADE"), primary_key=True
    )
    youtube_id: Mapped[str] = mapped_column(String(16), primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
