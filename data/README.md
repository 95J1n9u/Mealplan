# data/

식약처 원본과 사람이 고치는 자료를 둬요. 모든 CSV는 UTF-8(엑셀에서 저장할 때 "CSV UTF-8")이고,
재료 이름(name_ko)은 DB의 `foods.name_ko`와 글자까지 같아야 해요.

| 파일 | 내용 | 누가 쓰나 |
| --- | --- | --- |
| `raw/` | 식약처 API 원본 응답 (`cookrcp01_YYYYMMDD.json`), 공공데이터포털 CSV (`foods_raw_*.csv` 원재료, `foods_processed_*.csv` 가공식품). **git 제외** | `fetch_recipes.py`, `download_foods.py` |
| `food_aliases.csv` | 레시피 재료명 → foods 이름 (`alias,name_ko`, 예: `다진마늘,"마늘, 생것"` — 쉼표가 든 이름은 따옴표로 감싸요) | 사람 → `parse_recipes.py` |
| `own_foods.csv` | 원재료 데이터에 없는 재료 (두부, 간장, 고추장, 그릭요거트, 오트밀 등). 100g당 값, `source_note`(출처) 필수. 지금 값은 `build_own_foods.py`가 가공식품 표준데이터의 같은 종류 제품 중앙값으로 만든 것 | `build_own_foods.py`(또는 사람) → `import_reference.py` |
| `food_units.csv` | 단위 환산 (`계란 1개 = 50g`). unit은 개·큰술·작은술·컵·줌·g 중 하나 | 사람 → `import_reference.py` |
| `purchase_units.csv` | 장보기 구매 단위 (`15구 1판 = 900g`) | 사람 → `import_reference.py` |
| `food_allergens.csv` | 이름으로 알 수 없는 알레르기(아황산류 등)를 직접 붙임 | 사람 → `import_reference.py` |
| `review/` | 검수 시트(`dishes_*.csv`, `dish_ingredients_*.csv`), `unmatched.csv`, `fuzzy_matches.csv` | 스크립트 ↔ 사람 |

알레르기는 재료 이름·분류에서 자동으로 넓게 붙이고(`backend/app/allergens.py`), 지우지는 않아요.
잘못 붙은 알레르기를 지울 때는 DB에서 직접 지우고 이유를 남겨 주세요.

### 동의어 표에서 판단이 들어간 줄

- `새우`, `칵테일새우` → 흰다리새우 살: 국내에서 가장 흔한 새우로 가정
- `저염간장` → `간장`: 열량·탄단지는 비슷하고 나트륨만 달라요 (나트륨은 식단 계산에 안 씀)
- `멸치육수`, `다시마육수`, `육수` → `물`: 국물용 육수는 열량이 거의 없다고 보고 0으로 계산
- `밥` → `쌀밥`(가공식품 즉석밥 중앙값), `쌀` → `멥쌀_백미_생것`
