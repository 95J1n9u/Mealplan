# 메뉴 풀 늘리기 진행 상황

다음 세션은 이 파일과 `git log`를 먼저 읽고 이어서 해요. 숫자는 로컬 DB(씨앗 파일을 넣은 DB) 기준이에요.

## 목표 (2026-12-16 사용자와 합의)

- 검수 끝난 익숙한 메뉴 **1,000~1,200개**. 1차는 약 900개까지 늘린 뒤 평가하고, 2차에서 모자란 역할만 채워요.
- 역할별 목표: main 250~300, side 300~350, soup 120~150, one_dish 120~150, staple 50~60, snack 80~100.
- 용도(다이어트·유지·근력·벌크업)에 따라 메뉴 스타일을 우선 고를 수 있게 용도 태그를 붙여요.
  영양 숫자 목표는 최적화가 맞추고, 용도 태그는 "같은 숫자 안에서 어떤 스타일을 먼저 고를지"에만 써요.
- 낯선 메뉴(요리 대회식 창작 요리)는 **지우지 않고 숨겨요**(status=hidden 또는 낯선메뉴 태그).
  저장된 식단이 메뉴 id를 참조하고, 판단을 되돌릴 수 있어야 해서예요. 익숙한 메뉴를 먼저 채운 뒤 숨겨요.
- 운영 DB(Render)에는 사용자가 확인한 뒤 sync로 반영해요. 세션 안에서 운영 DB를 건드리지 않아요.

## 정한 기준

- **조사 목록**: `research.csv` (이름, 역할, 용도, 끼니). 웹 조사(다이어트·벌크업 식단 기사, 한국갤럽 선호 음식,
  국민건강통계 반찬 빈도)와 흔한 가정식을 바탕으로 만든 목록이에요. 레시피 글은 복사하지 않고 메뉴 이름·조합만 참고해요.
- **draft를 고치지 않고 새로 써요**: 조사 목록과 이름이 같은 draft 64개를 봤더니 여러 인분이 섞였거나(열량 2~10배),
  역할이 틀렸거나(불고기가 side), 재료가 빠져 있었어요. 그래서 흔한 메뉴는 1인분 기준으로 새로 써요(`own-ex-*`).
  같은 이름의 draft는 draft로 그대로 둬요(식단에 안 쓰여요).
- **작성 형식**: `batches/*.txt` 한 줄 형식 → `gen.py`가 `data/own_dishes.csv`, `data/own_dish_ingredients.csv`에 더해요.
  재료 짧은 이름은 `gen.py`의 ALIASES. 1인분 g은 흔한 가정식 레시피 기준 추정(밥 1공기 210g, 국 물 250~350g 등).
- **태그**: 모든 메뉴에 `익숙한메뉴`. research.csv에 있으면 `용도_다이어트|용도_유지|용도_근력|용도_벌크업`,
  끼니에 아침이면 `아침추천`, 도시락이면 `도시락추천`. 잡곡밥·흑미밥·곤약밥·콩밥은 `기본밥`(매일 써도 되는 밥).
- **검수**: `review_batch.py`로 시트를 만들고 `apply_review`로 반영. `check_dish()` 기준을 넘어야 reviewed.
  portion은 역할별 기본값(staple 0.5~2, soup 0.5~1.5, main 0.5~2, side 0.5~1.5, one_dish 0.7~1.5, snack 0.5~2).
- **키 이름**: `own-ex-st-NN`(staple) `-sp-`(soup) `-mn-`(main) `-sd-`(side) `-od-`(one_dish) `-sn-`(snack).

## 한 묶음 끝낼 때마다 (세션이 끊겨도 잃지 않게)

```bash
python3 data/menu_expansion/gen.py data/menu_expansion/batches/NN_xxx.txt --foods <foods 이름 목록>
cd backend
uv run python -m scripts.import_own_dishes --apply
PYTHONPATH=. uv run python ../data/menu_expansion/review_batch.py own-ex-xx- > ../data/review/dishes_ex_NN.csv
uv run python -m scripts.apply_review ../data/review/dishes_ex_NN.csv --apply
uv run python -m scripts.catalog_seed dump
# 이 파일의 진행 표를 고치고 커밋·푸시
```

foods 이름 목록: `PGPASSWORD=mealplan psql -h localhost -U mealplan -d mealplan -Atc "select name_ko from foods" > foods.txt`

## 진행 표

| 묶음 | 파일 | 메뉴 수 | 상태 |
| --- | --- | --- | --- |
| 1 | `batches/01_staple_soup.txt` | 54 (밥·죽 14, 국·찌개 39, 떡만둣국 1) | reviewed (`review/dishes_ex_01.csv`) |
| 2 | `batches/02_main.txt` | 60 (주반찬) | reviewed (`review/dishes_ex_02.csv`) |
| 3 | `batches/03_side.txt` | 79 (곁반찬: 달걀·조림·볶음·나물·무침·전·김치·샐러드) | reviewed (`review/dishes_ex_03.csv`) |
| 4 | `batches/04_one_dish.txt` | 64 (한 그릇: 김밥·비빔밥·덮밥·카레·볶음밥·국밥·면·파스타·포케·샌드위치) | reviewed (`review/dishes_ex_04.csv`) |
| 5 | `batches/05_snack.txt` | 41 (간식: 과일·견과·요거트·쉐이크·닭가슴살·떡·고구마) | reviewed (`review/dishes_ex_05.csv`) |
| 6 | `batches/06_main2.txt` | 67 (주반찬 2차: 돼지·소·닭·오리·생선·새우·두부·햄) | reviewed (`review/dishes_ex_06.csv`) |
| 7 | `batches/07_soup_side2.txt` | 51 (국·찌개 25, 곁반찬 23, 밥 3) | reviewed (`review/dishes_ex_07.csv`) |
| 8 | `batches/08_one_dish2.txt` | 45 (한 그릇 2차: 볶음밥·덮밥·죽·국수·쌀국수·리조또·토스트·샐러드·랩) | reviewed (`review/dishes_ex_08.csv`) |
| 9 | `batches/09_world.txt` | 79 (양식·중식·일식·동남아 집밥: 중식 24, 일식 24, 양식 26, 동남아 5. 겹친 오므라이스 뺌. 12개는 유튜브 설명란 재료에 맞추고 영상 고정: `backend/app/videos/pinned_videos.csv`) | reviewed (`review/dishes_ex_09.csv`) |

| 10 | `batches/10_protein_easy.txt` | 96 (2차: 쉬운 고단백 주반찬 72 — 닭가슴살·닭다리·돼지 안심/등심/뒷다리·소 우둔·연어·고등어·삼치·대구·새우·두부·달걀·오리를 양념별로, 쉬운 곁반찬 24) | reviewed (`review/dishes_ex_10.csv`) |
| 11 | `batches/11_one_dish_soup_easy.txt` | 40 (2차: 쉬운 고단백 덮밥 19·볶음밥 7, 가벼운 국 14) | reviewed (`review/dishes_ex_11.csv`) |

| 12 | `batches/12_breakfast_world_snack.txt` | 42 (3차: 아침 14 — 죽·주먹밥·토스트·요거트볼·스크램블, 양식 주반찬 10, 일식 주반찬 10, 고단백 간식 8) | reviewed (`review/dishes_ex_12.csv`) |

reviewed 합계: 454 → 508 → 568 → 647 → 711 → 752 → 819 → 870 → 915 → 994 → 1090 → 1130 → 1172

2차(2026-12-23): 단백질 목표가 높으면 닭가슴살만 반복되던 문제 때문에, 장보기 재료는 그대로 두고 양념·조리법을 바꾼 쉬운 고단백 메뉴를 늘렸어요. 136개 중 135개가 쉬운 요리 판정.

엔진 평가 (`eval_engine`, 메뉴 870개일 때): 350일 중 349일 허용 오차 안(99.7%), 단백질 부족 0일, M2 기준 통과.

## 다음 할 일

5. 숨김 후보 목록 `hidden_candidates.csv` 만듦 (hide 196, keep 5) → 사용자 확인 뒤 status=hidden으로 반영 (apply_review 시트로 status=hidden, 그다음 dump → 운영 DB는 sync --apply). 숨기면 익숙한 reviewed가 약 719개라 900을 채우려면 익숙한 메뉴 약 180개를 더 써야 해요 (주반찬·곁반찬 위주)
6. ~~`catalog_seed sync`가 상태·태그·재료 변경도 반영하게~~ 끝 (테스트 `tests/test_catalog_sync.py`). 운영 DB에는 사용자가 `sync`(미리보기) → `sync --apply`로 반영
7. ~~`eval_engine` 평가~~ 끝 (870개일 때 99.7%). 숨김 반영 뒤 다시 돌려 보기
8. 같은 이름 draft 64개: 새로 쓴 own-ex-* 메뉴와 겹치는 것은 draft로 그대로 둠 (엔진은 reviewed만 씀)

## 레시피를 영상에 맞추기 (rewrite.py)

검수 끝난 메뉴의 재료를 인기 영상 설명란 재료에 맞춰 고치고 그 영상을 고정해요 (`rewrites/NN.txt`, 형식은 rewrite.py 맨 위).
- 1차(`rewrites/01.txt`) 30개: 찌개·국·한 그릇 요리. 30개 모두 검수 기준 통과, 설명란 재료와 맞음 0.5 이상(설명 없음 1개: 비빔국수).
- 이름이 같은 메뉴(김치찌개·동태찌개 own/mafra)는 `pinned_videos.csv`에 `이름@출처`로 따로 고정해요.
- 미룬 것: 뭇국(영상이 모두 소고기뭇국 → 숨김 제안), 만둣국(mafra, 김치만두 영상 없음), 막국수·생태국·양배춧국·맑은대구탕(설명란 재료 없음) → 후보 더 찾기에서

## 사용자 확인이 필요한 것

- `hidden_candidates.csv`: 숨길 메뉴 196개(자동 판정 109, Claude 판단 80, 같은 이름 중복 12 중 일부). suggest 열이 hide면 숨기고 keep이면 남기자는 의견이에요. 아직 DB에는 반영 안 했어요.

- 견과류 간식은 1인분 30g으로 잡았어요(검수 기준 최소 30g). 한 줌 25g보다 조금 많아요.
- CSV 두 개(`own_dishes.csv`, `own_dish_ingredients.csv`)의 줄 끝을 `\n` 하나로 맞췄어요(이전엔 `\r\n`이 섞임). 그래서 diff가 커 보여요.
