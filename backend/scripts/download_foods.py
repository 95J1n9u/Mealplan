"""공공데이터포털 '전국통합식품영양성분정보' 표준데이터를 CSV로 받아요.

    uv run python -m scripts.download_foods                       # 원재료성 식품 → foods_raw_*.csv
    uv run python -m scripts.download_foods --dataset processed   # 가공식품 → foods_processed_*.csv
    uv run python -m scripts.download_foods --dataset dish        # 음식 → foods_dish_*.csv
    uv run python -m scripts.download_foods --dataset processed --api   # Open API로 전체 받기

기본은 포털 화면의 "CSV 다운로드" 버튼이 쓰는 공개 경로예요 (인증키 필요 없음). 이 경로는
5만 건까지만 줘서, 가공식품처럼 더 많은 데이터는 --api로 받아요. --api는 backend/.env의
DATA_GO_KR_API_KEY(공공데이터포털 일반 인증키, Decoding)를 쓰고, 데이터마다 활용신청이 필요해요.
포털이 해외(클라우드) 접속을 끊어서 PC에서 받아요 (맨 위 download_food_data.bat).
결과: data/raw/foods_<종류>_YYYYMMDD.csv (UTF-8, 첫 줄은 한글 열 이름)
"""

import argparse
import csv
import re
import sys
import time
from datetime import datetime
from urllib.parse import unquote

import httpx

from scripts._common import RAW_DIR

BASE = "https://www.data.go.kr"
DATASETS = {
    "raw": "15100065",  # 원재료성 식품
    "processed": "15100066",  # 가공식품 (자체 보정 재료, 기록용 log_foods)
    "dish": "15100070",  # 음식 (외식·가정식 완성 음식, 기록용 log_foods)
}
API_BASE = "https://api.data.go.kr/openapi/"
API_PATHS = {
    "processed": "tn_pubr_public_nutri_process_info_api",
    "dish": "tn_pubr_public_nutri_food_info_api",
}
# Open API 항목 이름 → 한글 열 이름 (app/ingest/log_foods.COLUMNS가 찾는 이름).
# 2026-12-24 실제 응답(가공식품)으로 맞췄어요. 여기 없는 항목은 파일 다운로드 열 목록으로 바꿔요.
API_KOREAN = {
    "foodCd": "식품코드",
    "foodNm": "식품명",
    "foodLv3Nm": "식품대분류명",
    "foodLv4Nm": "대표식품명",
    "nutConSrtrQua": "영양성분함량기준량",
    "enerc": "에너지(kcal)",
    "water": "수분(g)",
    "prot": "단백질(g)",
    "fatce": "지방(g)",
    "ash": "회분(g)",
    "chocdf": "탄수화물(g)",
    "sugar": "당류(g)",
    "fibtg": "식이섬유(g)",
    "nat": "나트륨(mg)",
    "servSize": "1회 섭취참고량",
    "foodSize": "식품중량",
    "mfrNm": "제조사명",
    "imptNm": "수입업체명",
    "distNm": "유통업체명",
}
PER_PAGE = 10000
API_ROWS = 1000


def _key_help(url: str, key: str) -> str:
    """키가 이 API에 등록 안 됐다는 오류: 어느 키를 보냈는지 앞뒤 4글자만 보여줘요."""
    masked = f"{key[:4]}…{key[-4:]} ({len(key)}글자)" if len(key) > 8 else "(너무 짧아요)"
    return (
        f"요청 실패: {url}\n"
        "공공데이터포털이 '등록되지 않은 서비스키'라고 해요.\n"
        f"보낸 키: {masked} — backend/.env 의 DATA_GO_KR_API_KEY\n"
        "확인할 것:\n"
        "  1. 포털 마이페이지 > 데이터활용 > Open API > 활용신청 현황에서 이 API를 누르고,\n"
        "     '일반 인증키(Decoding)'의 앞뒤 4글자가 위와 같은지 봐요.\n"
        "     (식품안전나라 키 MFDS_API_KEY 와 다른 키예요)\n"
        "  2. 웹에서 된 미리보기 주소의 serviceKey= 값과 같은 키인지 봐요.\n"
        "  3. 키가 같으면 포털 쪽 동기화가 늦은 거라 1~2시간 뒤 다시 해요."
    )


def get_json(client: httpx.Client, url: str, params=None) -> dict | list:
    secret = str((params or {}).get("serviceKey", "")) or None
    for attempt in range(5):
        try:
            res = client.get(url, params=params, timeout=120)
            res.raise_for_status()
            return res.json()
        except (httpx.HTTPError, ValueError) as e:
            if attempt == 4:
                # 주소(키 포함)는 보여주지 않고, 상태 번호와 응답 앞부분만 보여줘요.
                detail = type(e).__name__
                if isinstance(e, httpx.HTTPStatusError):
                    body = e.response.text[:300].replace("\n", " ")
                    if secret:
                        body = body.replace(secret, "***")
                    detail = f"{e.response.status_code}: {body}"
                    if "SERVICE_KEY_IS_NOT_REGISTERED" in body and secret:
                        sys.exit(_key_help(url, secret))
                sys.exit(f"요청 실패: {url} ({detail})")
            time.sleep(3 * (attempt + 1))
    raise AssertionError("unreachable")


def column_names(client: httpx.Client, pk: str) -> list[dict]:
    """파일 다운로드용 열 목록: [{"columCode": ..., "columNm": 한글 이름}]."""
    header = get_json(client, "/download/columList.json", {"pk": pk, "ext": "CSV"})
    assert isinstance(header, dict)
    return header["columList"]


def _key_norm(name: str) -> str:
    return re.sub(r"[^a-z0-9]", "", name.lower())


def korean_headers(item_keys: list[str], columns: list[dict]) -> list[str]:
    """API 항목 이름(영문)을 파일 다운로드의 한글 열 이름으로 바꿔요. 못 맞추면 영문 그대로."""
    by_code = {_key_norm(c["columCode"]): c["columNm"] for c in columns}
    return [by_code.get(_key_norm(k), k) for k in item_keys]


def download_file(client: httpx.Client, pk: str) -> tuple[list[str], list[list[str]], int]:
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
    rows: list[list[str]] = []
    for page in range(1, -(-total // PER_PAGE) + 1):
        data = get_json(client, "/download/standard.json", {**params, "page": page})
        assert isinstance(data, list)
        rows.extend([r.get(c["columCode"], "") or "" for c in columns] for r in data)
        print(f"{len(rows)}/{total}")
    return [c["columNm"] for c in columns], rows, total


def download_api(
    client: httpx.Client, dataset: str, key: str
) -> tuple[list[str], list[list[str]], int]:
    url = API_BASE + API_PATHS[dataset]
    items: list[dict] = []
    total = None
    page = 1
    while total is None or len(items) < total:
        params = {"serviceKey": key, "pageNo": page, "numOfRows": API_ROWS, "type": "json"}
        data = get_json(client, url, params)
        assert isinstance(data, dict)
        # 응답이 {"response": {"header", "body"}}일 때도, 바로 {"header", "body"}일 때도 있어요
        res = data.get("response", data)
        code = res.get("header", {}).get("resultCode")
        if code not in ("00", "0", None):
            msg = res.get("header", {}).get("resultMsg", "")
            if code == "03" and items:  # 데이터 없음: 끝까지 받았어요
                break
            sys.exit(f"API 오류 {code}: {msg} (활용신청 승인, DATA_GO_KR_API_KEY를 확인하세요)")
        body = res.get("body", {})
        total = int(body.get("totalCount") or 0)
        page_items = body.get("items") or []
        if isinstance(page_items, dict):  # 응답 모양이 {"item": [...]}일 때
            page_items = page_items.get("item") or []
        if not page_items:
            if not items:
                sys.exit(f"API 응답에 데이터가 없어요 (전체 {total}건)")
            break
        items.extend(page_items)
        print(f"{len(items)}/{total}")
        page += 1
        time.sleep(0.3)
    item_keys = list(items[0]) if items else []
    try:
        names = korean_headers(item_keys, column_names(client, DATASETS[dataset]))
    except (SystemExit, KeyError, AssertionError):
        names = item_keys
    names = [API_KOREAN.get(k, n) for k, n in zip(item_keys, names, strict=True)]
    unmatched = [k for k, n in zip(item_keys, names, strict=True) if k == n]
    if unmatched:
        print(f"한글 열 이름으로 못 바꾼 항목: {unmatched}")
    rows = [[str(it.get(k, "") or "") for k in item_keys] for it in items]
    return names, rows, total or 0


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset", choices=sorted(DATASETS), default="raw")
    parser.add_argument("--api", action="store_true", help="Open API로 전체 받기 (인증키 필요)")
    args = parser.parse_args()

    with httpx.Client(base_url=BASE) as client:
        if args.api:
            if args.dataset not in API_PATHS:
                sys.exit(f"--api는 {sorted(API_PATHS)}만 돼요.")
            from app.config import get_settings

            secret = get_settings().data_go_kr_api_key
            if secret is None or not secret.get_secret_value():
                sys.exit("DATA_GO_KR_API_KEY가 없어요. backend/.env에 넣어 주세요.")
            # Encoding 키(%가 섞인 것)를 넣었어도 Decoding 키로 바꿔 써요. httpx가 다시 인코딩해요.
            key = unquote(secret.get_secret_value().strip())
            names, rows, total = download_api(client, args.dataset, key)
        else:
            names, rows, total = download_file(client, DATASETS[args.dataset])

    RAW_DIR.mkdir(parents=True, exist_ok=True)
    path = RAW_DIR / f"foods_{args.dataset}_{datetime.now():%Y%m%d}.csv"
    with path.open("w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow(names)
        w.writerows(rows)
    print(f"{len(rows)}건을 {path}에 저장했어요.")
    if len(rows) != total:
        sys.exit(f"건수가 달라요: 받은 {len(rows)}, 전체 {total}")


if __name__ == "__main__":
    main()
