"""농림축산식품 공공데이터포털 레시피(기본정보·재료정보)를 받아 원본 그대로 data/raw/에 저장해요.

    uv run python -m scripts.fetch_mafra

- 인증키는 환경변수 MAFRA_API_KEY (backend/.env)에서 읽어요. 키는 화면과 파일에 남기지 않아요.
- 포털에 등록한 공인 IP에서만 호출돼요. 하루 기능별 1,000번까지라 한 번 받고 파일로만 가공해요.
결과: data/raw/mafra_recipes_YYYYMMDD.json ({"basic": [...], "ingredients": [...]})
"""

import json
import sys
import time
from datetime import UTC, datetime

import httpx

from app.config import get_settings
from scripts._common import RAW_DIR

BASE_URL = "http://211.237.50.150:7080/openapi/{key}/json/{grid}/{start}/{end}"
GRIDS = {
    "basic": "Grid_20150827000000000226_1",  # 레시피 기본정보 (이름, 나라, 유형, 분량, 열량)
    "ingredients": "Grid_20150827000000000227_1",  # 레시피 재료정보 (재료명, 용량)
}
PAGE_SIZE = 1000
MAX_PAGES = 20


def fetch_grid(client: httpx.Client, key: str, grid: str) -> list[dict]:
    rows: list[dict] = []
    total: int | None = None
    for page_no in range(MAX_PAGES):
        start = page_no * PAGE_SIZE + 1
        end = start + PAGE_SIZE - 1
        url = BASE_URL.format(key=key, grid=grid, start=start, end=end)
        try:
            res = client.get(url, timeout=60)
            res.raise_for_status()
            body = res.json().get(grid, {})
        except (httpx.HTTPError, ValueError) as e:
            # 오류 메시지에 들어 있을 수 있는 URL(키 포함)을 가려요.
            sys.exit(f"{grid} {start}~{end} 요청 실패: {str(e).replace(key, '***')}")
        result = body.get("result", {})
        if result.get("code") != "INFO-000":
            sys.exit(f"{grid} 응답 오류: {result.get('code')} {result.get('message')}")
        total = int(body.get("totalCnt", 0))
        rows.extend(body.get("row", []))
        print(f"{grid} {start}~{min(end, total)} 받음 (전체 {total}건)")
        if end >= total:
            break
        time.sleep(1)
    return rows


def main() -> None:
    secret = get_settings().mafra_api_key
    if secret is None or not secret.get_secret_value():
        sys.exit("MAFRA_API_KEY가 없어요. backend/.env에 넣어 주세요.")
    key = secret.get_secret_value()

    with httpx.Client() as client:
        data = {name: fetch_grid(client, key, grid) for name, grid in GRIDS.items()}
    data["fetched_at"] = datetime.now(UTC).isoformat()

    RAW_DIR.mkdir(parents=True, exist_ok=True)
    path = RAW_DIR / f"mafra_recipes_{datetime.now():%Y%m%d}.json"
    path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    print(
        f"레시피 {len(data['basic'])}건, 재료 {len(data['ingredients'])}줄을 {path}에 저장했어요."
    )


if __name__ == "__main__":
    main()
