"""M1 완료 기준 확인: 검수된 메뉴 30개 이상, kcal이 식약처 값 ±25% 안.

uv run python -m scripts.m1_status
"""

from app.ingest.loaders import m1_status
from scripts._common import run_db


def main() -> None:
    s = run_db(m1_status, commit=False)
    done = s["reviewed_within_25pct"] >= 30
    print(
        f"재료 {s['foods']}개, 검수된 메뉴 {s['reviewed']}개, "
        f"±25% 안 {s['reviewed_within_25pct']}개"
    )
    print(
        "M1 완료 기준 통과" if done else "M1 완료 기준: ±25% 안인 검수 메뉴가 30개 이상이어야 해요"
    )


if __name__ == "__main__":
    main()
