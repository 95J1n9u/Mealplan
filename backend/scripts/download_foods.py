"""공공데이터포털 '전국통합식품영양성분정보' 표준데이터를 CSV로 받아요.

    uv run python -m scripts.download_foods                       # 원재료성 식품 → foods_raw_*.csv
    uv run python -m scripts.download_foods --dataset processed   # 가공식품 → foods_processed_*.csv
    uv run python -m scripts.download_foods --dataset dish        # 음식 → foods_dish_*.csv

포털 화면의 "CSV 다운로드" 버튼이 쓰는 공개 경로를 그대로 써요 (인증키 필요 없음).
결과: data/raw/foods_<종류>_YYYYMMDD.csv (UTF-8, 첫 줄은 한글 열 이름)
"""

import argparse
import csv
import sys
import time
from datetime import datetime

import httpx

from scripts._common import RAW_DIR

BASE = "https://www.data.go.kr"
DATASETS = {
    "raw": "15100065",  # 원재료성 식품
    "processed": "15100066",  # 가공식품 (자체 보정 재료, 기록용 log_foods)
    "dish": "15100070",  # 음식 (외식·가정식 완성 음식, 기록용 log_foods)
}
PER_PAGE = 10000


def get_json(client: httpx.Client, url: str, params=None) -> dict | list:
    for attempt in range(5):
        try:
            res = client.get(url, params=params, timeout=120)
            res.raise_for_status()
            return res.json()
        except (httpx.HTTPError, ValueError) as e:
            if attempt == 4:
                sys.exit(f"요청 실패: {url} ({type(e).__name__})")
            time.sleep(3 * (attempt + 1))
    raise AssertionError("unreachable")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset", choices=sorted(DATASETS), default="raw")
    args = parser.parse_args()
    pk = DATASETS[args.dataset]

    with httpx.Client(base_url=BASE) as client:
        header = get_json(client, "/download/columList.json", {"pk": pk, "ext": "CSV"})
        assert isinstance(header, dict)
        columns = header["columList"]
        total = int(header["totalCount"])
        params = {
            "publicDataPk": pk,
            "colNmList": header["tableVO"]["colNmList"],
            "totalCount": total,
            "svcTableNm": header["tableVO"]["svcTableNm"],
            "perPage": PER_PAGE,
        }
        rows: list[dict] = []
        for page in range(1, -(-total // PER_PAGE) + 1):
            data = get_json(client, "/download/standard.json", {**params, "page": page})
            assert isinstance(data, list)
            rows.extend(data)
            print(f"{len(rows)}/{total}")

    RAW_DIR.mkdir(parents=True, exist_ok=True)
    path = RAW_DIR / f"foods_{args.dataset}_{datetime.now():%Y%m%d}.csv"
    with path.open("w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow([c["columNm"] for c in columns])
        for r in rows:
            w.writerow([r.get(c["columCode"], "") or "" for c in columns])
    print(f"{len(rows)}건을 {path}에 저장했어요.")
    if len(rows) != total:
        sys.exit(f"건수가 달라요: 받은 {len(rows)}, 전체 {total}")


if __name__ == "__main__":
    main()
