"""요리 영상 설명란 모으기: 영상에 맞춰 레시피 재료를 고칠 때 써요.

키는 backend/.env의 YOUTUBE_API_KEY.

uv run python -m scripts.video_descriptions                    # seed_videos.csv 후보 영상 전부
uv run python -m scripts.video_descriptions --dish 궁보계정 --dish 니쿠자가   # 몇 메뉴만

공식 API(videos.list)만 써요. 50개에 1단위라 전부 해도 수십 단위예요 (하루 10,000단위).
DB는 쓰지 않아요. 결과는 data/raw/video_descriptions.csv (git 제외)에 저장해요.
재료처럼 보이는 줄(양이나 단위가 있는 줄)은 ingredient_lines 열에 따로 뽑아요.
설명란 글은 재료 확인용으로만 쓰고 앱에 옮기지 않아요.
"""

import argparse
import asyncio
import csv
import re
import sys
from pathlib import Path

from app.config import get_settings
from app.videos.sync import load_seed
from app.videos.youtube import YouTubeApi

OUT = Path(__file__).resolve().parents[2] / "data" / "raw" / "video_descriptions.csv"
MAX_DESC = 3000
# 재료 줄: 숫자와 단위가 있거나 "약간·조금·적당량"
AMOUNT = re.compile(
    r"\d+(?:[./]\d+)?\s*(?:g|kg|ml|mL|L|T|t|큰술|작은술|스푼|숟가락|컵|개|알|장|쪽|줌|대|모|마리|봉|팩|공기|인분|cm)"
    r"|약간|조금|적당량|한\s?(?:꼬집|줌|스푼)"
)
SKIP = re.compile(r"http|구독|좋아요|알림|협찬|광고|문의|instagram|인스타|#", re.I)


def ingredient_lines(desc: str) -> list[str]:
    out = []
    for line in desc.splitlines():
        line = line.strip(" -•·*\t")
        if 2 <= len(line) <= 80 and AMOUNT.search(line) and not SKIP.search(line):
            out.append(line)
    return out


async def main(dishes: list[str]) -> None:
    key = get_settings().youtube_api_key
    if key is None or not key.get_secret_value():
        sys.exit("YOUTUBE_API_KEY가 없어요. backend/.env에 넣어 주세요.")
    seed = load_seed()
    if dishes:
        missing = [d for d in dishes if d not in seed]
        if missing:
            print("후보 영상이 없는 메뉴:", ", ".join(missing))
        seed = {d: seed[d] for d in dishes if d in seed}
    ids = sorted({i for v in seed.values() for i in v})
    print(f"메뉴 {len(seed)}개, 영상 {len(ids)}개 설명란 읽는 중...")
    info = await YouTubeApi(key.get_secret_value()).descriptions(ids)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    found = 0
    with OUT.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["dish", "video_id", "title", "channel", "ingredient_lines", "description"])
        for dish, vids in seed.items():
            for vid in vids:
                if vid not in info:
                    continue
                title, channel, desc = info[vid]
                lines = ingredient_lines(desc)
                found += bool(lines)
                w.writerow([dish, vid, title, channel, "\n".join(lines), desc[:MAX_DESC]])
    print(f"저장함: {OUT} (읽은 영상 {len(info)}개, 재료 줄이 있는 영상 {found}개)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dish", action="append", default=[], help="메뉴 이름 (여러 번 가능)")
    asyncio.run(main(parser.parse_args().dish))
