"""설정의 "의견 보내기"로 받은 글 보기 (읽기만 해요, 새 글부터).

uv run python -m scripts.read_feedback            # 최근 30일
uv run python -m scripts.read_feedback --days 7
"""

import argparse
from datetime import UTC, datetime, timedelta

from sqlalchemy import select

from app.models import Feedback
from app.services.usage import KST
from scripts._common import run_db

KIND_LABELS = {
    "bug": "불편해요",
    "idea": "이런 게 있으면 좋겠어요",
    "menu": "메뉴·영양이 이상해요",
    "other": "기타",
}


async def recent(session, days: int) -> list[Feedback]:
    since = datetime.now(UTC) - timedelta(days=days)
    rows = await session.execute(
        select(Feedback).where(Feedback.created_at >= since).order_by(Feedback.created_at.desc())
    )
    return list(rows.scalars())


def lines(rows: list[Feedback]) -> list[str]:
    """누가 보냈는지는 보여 주지 않아요."""
    out = []
    for f in rows:
        when = f.created_at.astimezone(KST).strftime("%Y-%m-%d %H:%M")
        head = f"[{when}] {KIND_LABELS.get(f.kind, f.kind)}"
        out += [f"{head} ({f.platform})" if f.platform else head, f.text, ""]
    return out


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--days", type=int, default=30)
    days = p.parse_args().days
    rows = run_db(lambda s: recent(s, days), commit=False)
    print(f"최근 {days}일 동안 받은 의견 {len(rows)}개\n")
    print("\n".join(lines(rows)))


if __name__ == "__main__":
    main()
