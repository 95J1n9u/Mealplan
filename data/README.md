# data/

식약처 원본과 사람이 고치는 자료를 둬요. 모든 CSV는 UTF-8(엑셀에서 저장할 때 "CSV UTF-8")이고,
재료 이름(name_ko)은 DB의 `foods.name_ko`와 글자까지 같아야 해요.

| 파일 | 내용 | 누가 쓰나 |
| --- | --- | --- |
| `raw/` | 식약처 API 원본 응답 (`cookrcp01_YYYYMMDD.json`), 내려받은 CSV. **git 제외** | `fetch_recipes.py` |
| `food_aliases.csv` | 레시피 재료명 → foods 이름 (`alias,name_ko`, 예: `다진마늘,"마늘, 생것"` — 쉼표가 든 이름은 따옴표로 감싸요) | 사람 → `parse_recipes.py` |
| `own_foods.csv` | 데이터에 없거나 이름이 다른 재료 (닭가슴살, 오트밀, 그릭요거트, 프로틴 음료 등). 100g당 값, `source_note`(출처) 필수 | 사람 → `import_reference.py` |
| `food_units.csv` | 단위 환산 (`계란 1개 = 50g`). unit은 개·큰술·작은술·컵·줌·g 중 하나 | 사람 → `import_reference.py` |
| `purchase_units.csv` | 장보기 구매 단위 (`15구 1판 = 900g`) | 사람 → `import_reference.py` |
| `food_allergens.csv` | 이름으로 알 수 없는 알레르기(아황산류 등)를 직접 붙임 | 사람 → `import_reference.py` |
| `review/` | 검수 시트(`dishes_*.csv`, `dish_ingredients_*.csv`), `unmatched.csv`, `fuzzy_matches.csv` | 스크립트 ↔ 사람 |

알레르기는 재료 이름·분류에서 자동으로 넓게 붙이고(`backend/app/allergens.py`), 지우지는 않아요.
잘못 붙은 알레르기를 지울 때는 DB에서 직접 지우고 이유를 남겨 주세요.
