"""가공식품 표준데이터로 자체 보정 재료(data/own_foods.csv)를 만들어요.

    uv run python -m scripts.build_own_foods ../data/raw/foods_processed_YYYYMMDD.csv

원재료 데이터에 없는 두부·간장·고추장 같은 가공 재료는, 가공식품 표준데이터에서 같은 대표식품명
(필요하면 제품명 단어로 더 좁힘) 제품들의 100g당 영양 중앙값으로 만들어요. 출처 메모에 근거가
된 데이터, 기준일자, 제품 수를 남겨요. 숫자를 손으로 지어내지 않아요.
"""

import argparse
import csv
import statistics
import sys
from dataclasses import dataclass
from pathlib import Path

from app.ingest.foods_csv import basis_factor, parse_number
from scripts._common import DATA_DIR


@dataclass(frozen=True)
class Spec:
    name: str  # 만들 재료 이름 (foods.name_ko)
    reps: tuple[str, ...]  # 대표식품명
    include: tuple[str, ...] = ()  # 제품명에 하나라도 들어 있어야 함
    exclude: tuple[str, ...] = ()  # 제품명에 들어 있으면 뺌
    aisle: str = "etc"
    pantry: bool = False
    group: str = "가공식품"
    min_n: int = 3


SPECS = [
    Spec(
        "두부", ("두부",), exclude=("순두부", "연두부", "튀김", "유부", "부침"), aisle="dairy_egg"
    ),
    Spec("순두부", ("두부",), include=("순두부", "연두부"), aisle="dairy_egg"),
    Spec("유부", ("유부",), aisle="dairy_egg"),
    Spec("간장", ("간장",), aisle="sauce", pantry=True),
    Spec("진간장", ("간장",), include=("진간장",), aisle="sauce", pantry=True),
    Spec("국간장", ("간장",), include=("국간장",), aisle="sauce", pantry=True),
    Spec("고추장", ("고추장",), aisle="sauce", pantry=True),
    Spec("된장", ("된장",), aisle="sauce", pantry=True),
    Spec("청국장", ("청국장",), aisle="sauce"),
    Spec("쌈장", ("혼합장",), include=("쌈장",), aisle="sauce", pantry=True),
    Spec("식초", ("식초",), aisle="sauce", pantry=True),
    Spec("마요네즈", ("마요네즈",), aisle="sauce", pantry=True),
    Spec("토마토케첩", ("토마토케첩",), aisle="sauce", pantry=True),
    # 카레 분말 제품이 2개뿐이라 최소 개수를 2로 낮춰요.
    Spec("카레가루", ("카레",), include=("분말", "가루", "파우더"), aisle="sauce", min_n=2),
    Spec("굴소스", ("기타 소스류",), include=("굴소스",), aisle="sauce", pantry=True),
    Spec("액젓", ("젓갈/액젓",), include=("액젓",), aisle="sauce", pantry=True),
    Spec("슬라이스치즈", ("치즈",), include=("슬라이스",), aisle="dairy_egg"),
    Spec("모짜렐라치즈", ("치즈",), include=("모짜렐라", "모차렐라"), aisle="dairy_egg"),
    Spec("그릭요거트", ("농후발효유",), include=("그릭",), aisle="dairy_egg"),
    Spec(
        "플레인요거트",
        ("농후발효유", "발효유"),
        include=("플레인",),
        exclude=("그릭",),
        aisle="dairy_egg",
    ),
    Spec("버터", ("버터",), aisle="dairy_egg"),
    Spec("생크림", ("유크림",), aisle="dairy_egg"),
    Spec("두유", ("두유",), aisle="dairy_egg"),
    Spec("식용유", ("콩기름(대두유)",), aisle="sauce", pantry=True),
    Spec("카놀라유", ("유채씨유/카놀라유",), aisle="sauce", pantry=True),
    Spec("소면", ("국수",), include=("소면",), aisle="grain"),
    Spec("국수", ("국수",), aisle="grain"),
    Spec("당면", ("당면",), aisle="grain"),
    Spec(
        "스파게티면",
        ("파스타",),
        include=("스파게티", "파스타면"),
        exclude=("소스",),
        aisle="grain",
    ),
    Spec("칼국수면", ("칼국수",), aisle="grain"),
    Spec("우동면", ("우동면",), aisle="grain"),
    Spec("쌀국수", ("쌀국수",), aisle="grain"),
    Spec("냉면", ("메밀국수/냉면국수",), aisle="grain"),
    Spec("라면", ("라면",), aisle="grain"),
    Spec("밀가루", ("밀가루",), aisle="grain", pantry=True),
    Spec("부침가루", ("부침가루/튀김가루/믹스",), include=("부침",), aisle="grain", pantry=True),
    Spec("튀김가루", ("부침가루/튀김가루/믹스",), include=("튀김",), aisle="grain", pantry=True),
    Spec("빵가루", ("빵가루",), aisle="grain"),
    Spec("오트밀", ("시리얼",), include=("오트", "귀리"), aisle="grain"),
    Spec("그래놀라", ("시리얼",), include=("그래놀라",), aisle="grain"),
    Spec("식빵", ("식빵",), aisle="grain"),
    Spec("가래떡", ("떡",), include=("가래떡", "떡국"), aisle="grain"),
    Spec("떡볶이떡", ("떡",), include=("떡볶이",), aisle="grain"),
    Spec(
        "쌀밥",
        ("밥류",),
        include=("백미", "흰밥", "햇반"),
        exclude=("볶음", "비빔", "덮밥", "현미"),
        aisle="grain",
    ),  # fmt: skip
    Spec("현미밥", ("밥류",), include=("현미",), exclude=("볶음", "비빔", "덮밥"), aisle="grain"),
    Spec("물엿", ("물엿",), aisle="sauce", pantry=True),
    Spec("올리고당", ("시럽", "당류가공품"), include=("올리고",), aisle="sauce", pantry=True),
    Spec("어묵", ("어묵",), aisle="seafood"),
    Spec("참치통조림", ("참치",), aisle="seafood"),
    Spec("햄", ("햄",), aisle="meat"),
    Spec("소시지", ("소시지",), aisle="meat"),
    Spec("베이컨", ("베이컨",), aisle="meat"),
    Spec("배추김치", ("배추김치",), aisle="veg"),
    Spec("단무지", ("단무지/피클",), include=("단무지",), aisle="veg"),
    Spec("땅콩버터", ("땅콩버터",), aisle="sauce"),
    Spec("프로틴음료", ("액상음료",), include=("프로틴",), aisle="dairy_egg"),
    # 중식·일식·양식 메뉴용 양념과 재료 (원재료 데이터에 없음)
    Spec("짜장소스", ("기타 소스류",), include=("짜장",), aisle="sauce", pantry=True),
    Spec("쯔유", ("기타 소스류",), include=("쯔유",), aisle="sauce", pantry=True),
    Spec(
        "데리야끼소스",
        ("기타 소스류",),
        include=("데리야끼", "데리야키"),
        aisle="sauce",
        pantry=True,
    ),
    Spec(
        "돈가스소스",
        ("기타 소스류",),
        include=("돈까스소스", "돈가스소스"),
        aisle="sauce",
        pantry=True,
    ),
    Spec("칠리소스", ("기타 소스류",), include=("칠리",), aisle="sauce", pantry=True),
    Spec("고추기름", ("향미유",), include=("고추기름",), aisle="sauce", pantry=True),
    Spec("와사비", ("향신료",), include=("와사비",), aisle="sauce", pantry=True),
    Spec("미소된장", ("기타 소스류", "된장"), include=("미소",), aisle="sauce", pantry=True),
    Spec("크림치즈", ("치즈",), include=("크림치즈",), aisle="dairy_egg"),
    Spec("파마산치즈", ("치즈",), include=("파마산",), aisle="dairy_egg"),
    Spec("라이스페이퍼", ("라이스페이퍼",), aisle="grain"),
    Spec("캐슈넛", ("견과류",), include=("캐슈",), aisle="grain"),
    # 5차 검수 때 레시피에 자주 나와 추가
    Spec("만두피", ("만두피",), exclude=("춘권", "튀김", "야빙"), aisle="grain"),
    Spec("게맛살", ("어육가공품",), include=("맛살",), exclude=("튀김", "칩"), aisle="seafood"),
    Spec("또띠아", ("또띠아/난",), include=("또띠아", "또르띠야", "또띨라"), aisle="grain"),
    Spec(
        "머스터드",
        ("기타 소스류", "향신료", "드레싱"),
        include=("머스타드", "머스터드"),
        exclude=("허니",),
        aisle="sauce",
        pantry=True,
    ),
    Spec("토마토소스", ("기타 소스류",), include=("토마토",), exclude=("케첩",), aisle="sauce"),
    Spec("콩가루", ("두류가공품",), include=("콩가루",), aisle="grain"),
    Spec("조청", ("물엿",), include=("조청",), aisle="sauce", pantry=True),
    # 외부 검토(GPT) 반영: 발사믹·육수를 식초·물로 대신하던 것을 제품 값으로 바꿔요.
    Spec(
        "발사믹식초", ("식초",), include=("발사믹",), exclude=("간장",), aisle="sauce", pantry=True
    ),
    Spec(
        "사골육수",
        ("국/탕류",),
        include=("사골곰탕", "사골육수", "사골국물"),
        exclude=("미역", "만두", "떡"),
        aisle="sauce",
    ),
    Spec("연유", ("연유", "당류가공품"), include=("연유",), aisle="dairy_egg", min_n=2),
]

FIELDS = [
    "name_ko", "group", "aisle_code", "is_pantry", "kcal_100g", "protein_100g", "carb_100g",
    "fat_100g", "sugar_100g", "sodium_mg_100g", "source_note",
]  # fmt: skip
NUTRIENTS = {
    "kcal_100g": "에너지(kcal)",
    "protein_100g": "단백질(g)",
    "carb_100g": "탄수화물(g)",
    "fat_100g": "지방(g)",
    "sugar_100g": "당류(g)",
    "sodium_mg_100g": "나트륨(mg)",
}
# 정의상 영양이 0인 재료 (데이터에서 가져올 필요 없음)
# 소금·올리브유·들기름·도토리묵처럼 원재료 데이터에 있는 재료는 여기 넣지 않아요.
FIXED = [
    {
        "name_ko": "물", "group": "물", "aisle_code": "etc", "is_pantry": "1",
        "kcal_100g": "0", "protein_100g": "0", "carb_100g": "0", "fat_100g": "0",
        "sugar_100g": "0", "sodium_mg_100g": "0", "source_note": "물: 영양 0으로 정의",
    },
]  # fmt: skip


def median(values: list[float]) -> str:
    return f"{statistics.median(values):.2f}" if values else ""


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("processed_csv", type=Path)
    args = parser.parse_args()

    with args.processed_csv.open(encoding="utf-8", newline="") as f:
        rows = list(csv.DictReader(f))
    base_dates = sorted({r.get("데이터기준일자", "") for r in rows if r.get("데이터기준일자")})
    base_date = base_dates[-1] if base_dates else "?"

    out = list(FIXED)
    for spec in SPECS:
        picked = [
            r
            for r in rows
            if r["대표식품명"] in spec.reps
            and (not spec.include or any(w in r["식품명"] for w in spec.include))
            and not any(w in r["식품명"] for w in spec.exclude)
            and parse_number(r["에너지(kcal)"]) is not None
        ]
        if len(picked) < spec.min_n:
            print(f"  건너뜀 {spec.name}: 제품 {len(picked)}개 (최소 {spec.min_n})")
            continue
        row = {
            "name_ko": spec.name,
            "group": spec.group,
            "aisle_code": spec.aisle,
            "is_pantry": "1" if spec.pantry else "",
        }
        for field, col in NUTRIENTS.items():
            values = []
            for r in picked:
                v = parse_number(r[col])
                if v is not None:
                    values.append(v * basis_factor(r["영양성분함량기준량"]))
            row[field] = median(values)
        rule = f"대표식품명 {'/'.join(spec.reps)}"
        if spec.include:
            rule += f", 제품명에 {'/'.join(spec.include)}"
        if spec.exclude:
            rule += f", {'/'.join(spec.exclude)} 제외"
        row["source_note"] = (
            f"식약처 전국통합식품영양성분정보 가공식품 표준데이터(공공데이터포털 15100066, "
            f"기준일자 {base_date}) {rule} 제품 {len(picked)}개의 100g당 중앙값"
        )
        out.append(row)

    path = DATA_DIR / "own_foods.csv"
    with path.open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=FIELDS)
        w.writeheader()
        w.writerows(out)
    print(f"자체 재료 {len(out)}개를 {path}에 썼어요.")
    if len(out) <= len(FIXED):
        sys.exit("만든 재료가 없어요")


if __name__ == "__main__":
    main()
