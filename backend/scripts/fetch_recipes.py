"""식품안전나라 조리식품 레시피 DB(COOKRCP01)를 받아 원본 그대로 data/raw/에 저장해요.

    uv run python -m scripts.fetch_recipes

- 인증키는 환경변수 MFDS_API_KEY (backend/.env)에서 읽어요. 키는 화면과 파일에 남기지 않아요.
- 한 번에 최대 1,000건, 날짜 조건 없이 부르면 시간당 100번까지라서 호출 사이에 1초 쉬어요.
- 가공(parse_recipes)은 이 파일로만 해요. 개발 중에 API를 반복 호출하지 않으려고요.
"""

import json
import sys
import time
from datetime import UTC, datetime

import httpx

from app.config import get_settings
from scripts._common import RAW_DIR

BASE_URL = "http://openapi.foodsafetykorea.go.kr/api/{key}/COOKRCP01/json/{start}/{end}"
PAGE_SIZE = 1000
MAX_PAGES = 20


def fetch_page(client: httpx.Client, key: str, start: int, end: int) -> dict:
    url = BASE_URL.format(key=key, start=start, end=end)
    try:
        res = client.get(url, timeout=60)
        res.raise_for_status()
        return res.json()
    except (httpx.HTTPError, ValueError) as e:
        # 오류 메시지에 들어 있을 수 있는 URL(키 포함)을 가려요.
        sys.exit(f"{start}~{end} 요청 실패: {str(e).replace(key, '***')}")


def main() -> None:
    secret = get_settings().mfds_api_key
    if secret is None or not secret.get_secret_value():
        sys.exit("MFDS_API_KEY가 없어요. backend/.env에 넣어 주세요.")
    key = secret.get_secret_value()

    pages: list[dict] = []
    total: int | None = None
    with httpx.Client() as client:
        for page_no in range(MAX_PAGES):
            start = page_no * PAGE_SIZE + 1
            end = start + PAGE_SIZE - 1
            data = fetch_page(client, key, start, end)
            body = data.get("COOKRCP01", {})
            result = body.get("RESULT", {})
            if result.get("CODE") not in ("INFO-000", None):
                sys.exit(f"API 오류: {result.get('CODE')} {result.get('MSG')}")
            pages.append(data)
            total = int(body.get("total_count", 0))
            print(f"{start}~{end} 받음 (전체 {total}건)")
            if end >= total:
                break
            time.sleep(1)

    RAW_DIR.mkdir(parents=True, exist_ok=True)
    now = datetime.now(UTC)
    path = RAW_DIR / f"cookrcp01_{now:%Y%m%d}.json"
    payload = {"service": "COOKRCP01", "fetched_at": now.isoformat(), "pages": pages}
    path.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
    rows = sum(len(p.get("COOKRCP01", {}).get("row", []) or []) for p in pages)
    print(f"{rows}건을 {path}에 저장했어요.")


if __name__ == "__main__":
    main()
