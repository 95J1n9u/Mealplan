# CLAUDE.md

식단표 앱: 건강한 식단을 다양하게 제공하는 앱 (2026-12-24 정함. 운동하는 사람 전용 앱이 아니에요). "목표 입력 → 3일 식단 → 메뉴 바꾸기 → 먹은 메뉴로 고치기 → 장보기 목록" 모바일 앱.
기준 문서는 [식단표 앱 개발 명세서 (v1)](https://claude.ai/artifact/SEYettUQAJqNyGZr4rFjF6). 이 파일과 명세서가 다르면 명세서를 따르고, 이 파일을 고쳐요.

대화와 문서, 커밋 메시지 설명, 코드 주석은 한국어로 써요. 식별자(변수·함수·테이블 이름)는 영어로 써요.

## 기술 스택

| 부분 | 기술 |
| --- | --- |
| 앱 | Flutter (Dart), Riverpod, go_router, dio (이후 freezed, flutter_secure_storage) — iOS, Android만, 웹 없음 |
| 서버 | Python 3.12, FastAPI(비동기), SQLAlchemy 2.0(async), Alembic, Pydantic v2, uv로 패키지 관리 |
| DB | PostgreSQL 16 (로컬은 `docker compose`) |
| 최적화 | OR-Tools `pywraplp` + SCIP (대안 PuLP/CBC, `planner/optimizer.py` 한 곳에 모음) |
| AI | Claude API, 공식 `anthropic` Python SDK. 모델은 환경변수 `LLM_MODEL`, 기본 `claude-haiku-5-5` (`claude-sonnet-5-5`와 비교 예정) |
| 결제 | RevenueCat (`purchases_flutter`), 권한 이름 `premium` |
| 호스팅 | Railway (서비스 + PostgreSQL) |

## 꼭 지킬 규칙

1. **영양 숫자는 `foods` 테이블에서만 계산해요.** 기준은 언제나 `foods`(재료 100g당 영양)이고, 메뉴·식단 영양은 `dish_ingredients × foods`로 계산한 값이에요 (`in_nutrition=false`인 재료는 장보기·알레르기에만 쓰고 영양 계산에서는 빼요). 레시피 DB의 열량 같은 외부 값은 참고로만 저장하고 앱에 보여주지 않아요.
2. **LLM은 메뉴 id만 골라요.** 칼로리·그램·영양 숫자는 LLM이 만들지 않고, 서버(검사기, 최적화)가 모두 계산해요. 예외: 사진 기록에서는 AI가 음식 이름과 양 단계(적게·보통·많이 → 0.7·1·1.5인분)만 골라요. 영양은 DB 1인분 값 × 그 양이에요 (2026-12-24 허용). AI 코치(구독, `services/coach.py`)는 서버 도구가 DB에서 꺼내 준 숫자만 옮기거나 더해서 말해요(숫자를 만들지 않게 프롬프트로 막음, 2026-12-24 허용). LLM 응답의 id는 카탈로그·금지 목록·끼니 틀로 다시 검사하고, 실패하면 규칙 선택기로 대체해요.
3. **단백질은 목표 아래로 내려가지 않아요.** 최적화에서 단백질 합계 ≥ 목표는 강한 조건이에요. 다른 목표: 하루 칼로리 ±5%, 탄수화물 ±10%(최소 10g), 지방 ±10g (탄수화물은 2026-12-24 비율로 바꿈).
4. **알레르기 재료는 어떤 경로로도 식단에 들어가지 않아요.** (AI, 규칙 선택기, 바꾸기, 먹은 걸로 고치기 모두)
5. **비밀값은 서버 환경변수에만 둬요.** `ANTHROPIC_API_KEY`, JWT 키, RevenueCat·카카오·Apple·식약처·유튜브 키 모두. Flutter 코드, 앱 빌드 설정, 저장소 어디에도 넣지 않아요. `.env`는 git 제외, `backend/.env.example`에는 이름만 두고 값은 비워요. 앱은 우리 서버만 부르고, Claude는 서버만 불러요.
6. **개인정보를 LLM에 보내지 않아요.** 이름, 몸무게, 키, 나이, user_id 등은 프롬프트에 넣지 않아요. 키·몸무게는 서버에 저장하지도 않아요(앱 안에서만 계산). `request_note`는 100자로 자르고, 로그에 키·요청 원문·건강 관련 값을 남기지 않아요. `llm_calls`에는 모델, 토큰 수, 캐시 토큰, 시간, 성공 여부만 남겨요.
7. **레시피는 사진 대신 메뉴마다 유튜브 영상 1개를 연결해요.** `dish_videos` 테이블로 관리해요. 서버에 `YOUTUBE_API_KEY`가 있으면 매일 영상이 없는 메뉴(새 메뉴 포함)를 찾아 붙이고(`app/videos/`), 7일마다 사라진 영상을 점검해요. 사람이 고른 영상(`source=manual`)은 자동으로 바꾸지 않아요. 앱의 "영상이 이상해요" 신고는 자동 영상을 바로 내리고 다음 찾기 때 다른 영상을 골라요. 레시피 DB의 조리 사진은 앱에 쓰지 않아요.

## 폴더 구조

```
CLAUDE.md
docker-compose.yml        # 로컬 PostgreSQL 16
.github/workflows/ci.yml  # ruff, pytest, flutter analyze, flutter test
backend/
  app/
    main.py, config.py (환경변수), db.py (async 엔진·세션)
    api/        # 라우터. 기능 API는 /v1 아래, /health만 밖에
    models/     # SQLAlchemy 모델 28개 테이블 (user, food, plan). Alembic이 models/__init__ 를 읽음
    allergens.py  # 알레르기 코드와 재료 이름 → 코드 자동 추정 (넓게 잡음)
    nutrition.py  # foods 100g당 값으로만 영양 합계 계산
                  # log_foods(식약처 음식·가공식품)는 먹은 걸 기록할 때 완성 음식·제품을 찾는 용도. 식단 엔진은 안 써요
    eaten_weight.py  # 먹는 무게 추정(끓여 날아가는 물 빼기)과 국물 요리 판정. 한 끼 무게 제한·국물 하나만에 씀
    cook_effort.py   # 만들기 난이도(쉬움·보통·어려움) 판정. 쉬운 요리 위주 식단(기본 켜짐)에 씀, 태그 쉬운요리·어려운요리로 바로잡음.
                     # 콩·쌀 불리기처럼 담가 두는 시간은 어려움으로 안 쳐요
    amount_text.py   # 먹는 양을 생활 단위로 적어요 (밥 → 즉석밥 N개, 통닭 → 반 마리, 달걀 2개, 1인분 반). 그램은 옆에 같이 보여줘요
    kitchen_units.py # 재료 양의 부엌 단위 (간장 1큰술 17g, 마늘 1쪽 5g). 메뉴 상세 API가 재료마다 unit·unit_g로 알려주고
                     # 앱(cook/kitchen_amount.dart)이 먹을 양에 맞춰 적어요. 영양 계산에는 안 써요
    vegetables.py    # 메뉴에 든 채소 양(향신 채소·감자·과일 빼고, 해조류·김치 포함). 재료 표에 식이섬유·비타민이 없어 채소로 대신 봐요.
                     # 엔진이 점심·저녁마다 채소 70g, 하루 나트륨 2000mg을 되도록 지켜요 (벌점, 2026-12-24).
                     # 다 짠 뒤에도 채소가 거의 없는 점심·저녁에는 목표가 안 깨지는 만큼 채소 반찬을 하나 더해요 (week._add_veg, 2026-12-25)
    shelf_life.py    # 재료 보관 기간(냉장 며칠, 냉동 되는지) 규칙. 엔진이 남은 재료를 언제까지 쓸 수 있는지, 다음 식단에 넘길지,
                     # 장보기 보관 안내(keep_tip)에 써요. 다음 식단은 앞 식단에서 산다고 체크하고 남은 재료(shopping_items.bought_on)부터 써요
    name_search.py   # 먹은 메뉴 이름 찾기: 두 글자 조각 색인(log_foods 41만 줄, 마이그레이션 0018의 name_grams), 띄어쓰기 무시,
                     # 치는 중인 한글(감잦, 감자졸)도 찾기 (2026-12-25)
    name_index.py    # 그 색인을 서버가 켜진 뒤 뒤에서 만들어요. 배포 때(마이그레이션) 오래 걸리는 일을 하면 Render가 15분 뒤 배포를 취소해요.
                     # 큰 표를 건드리는 색인·데이터 채우기는 마이그레이션에 넣지 말고 이렇게 해요 (2026-12-25)
    familiar.py      # 낯선 메뉴(요리 대회 레시피 같은 창작 요리) 판정. 엔진이 고를 때 빼요, 태그 익숙한메뉴·낯선메뉴로 바로잡음
    food_groups.py   # 싫어하는 재료 묶기 (2027-01-01): 오이를 고르면 품종이 달라도 모두 빼요. 번호가 0보다 작으면 무리 전체(돼지고기 전체),
                     #   BROAD_BASE보다 작으면 버섯·생선·조개 전체. 고르는 화면은 /v1/foods/dislike-search. DB 읽기는 services/dislikes.py
    eat_out.py, eat_out.csv  # 자주 먹는 외식 메뉴 90가지의 식당 1인분(그램)·알레르기·주재료. 영양은 log_foods 100g당 값 × 그램.
                     #   먹은 메뉴 검색에서 먼저 보여주고, 외식 메뉴 룰렛(/v1/eat-out)은 알레르기·싫어하는 재료가 든 메뉴를 빼요
    ingest/     # 식약처 데이터 가져오기: foods_csv, recipe_parser, review(검수 기준), loaders(DB)
    schemas/    # Pydantic 요청·응답 (예정)
    planner/    # 식단 엔진 (DB 없는 순수 함수): templates(끼니 틀), candidates(후보 거르기), rule_picker(규칙 선택기),
                # optimizer(메뉴·양 정수 최적화), combo(한 끼 안 어색한 조합), week(AI 없는 일주일), rebalance(재조정),
                # shopping(장보기), catalog(DB 읽기)
                # llm(Claude 호출, 실패는 상태로), llm_prompt(프롬프트·출력 스키마), validator(서버 검사),
                # ai_week(AI 식단 + 대체 경로, 바꾸기 메모), llm_log(llm_calls 기록),
                # taste(입맛: 가입할 때 선호 메뉴 3단계 고르기, 가중치, 바꾸기·먹은 메뉴로 학습. AI 안 씀)
                # basket(이번 주 장바구니: 적은 재료로 여러 메뉴를 만들 수 있게 재료를 먼저 정하고 그 안에서 짜요. AI도 그 안에서 골라요)
                #   마늘·양파·대파·참깨(types.COMMON_KEYS)는 새로 살 재료로 안 세요. 최근 먹은 메인은 14일, 반찬·국은 7일,
                #   단백질 보충 간식(구운 두부 등)은 3일 쉬고 (candidates.REST_DAYS, BOOST_REST_DAYS, 2026-12-25), 쉬는 메뉴는 목표를 못 맞춘 날에만 다시 써요. 남은 재료는 다른 요리로 이어 써요 (2026-12-24)
                # 1인 가구 점심·저녁은 "밥+주반찬", "밥+든든한 찌개(단백질 12g 이상, types.is_stew)", 한 그릇 요리 중 하나예요 (templates.SOLO_MEAL_PATTERNS).
                #   찌개도 주반찬처럼 14일 쉬고, 같은 날 두부·달걀 메뉴는 되도록 한 번만 넣어요 (combo.day_same_side_protein, 2026-12-25)
                # 같은 주재료는 3일에 2번, 7일에 4번까지가 기본이에요 (combo.food_uses_free, 2026-12-25). 장바구니는 채소 반찬을
                #   같은 채소로 2가지까지만 세고(basket.Need.per_food), AI 답은 검사기(validator.Worn)가 같은 날 같은 고기·생선과
                #   넘친 재료를 바꿔요. AI 메뉴로 목표를 못 맞춘 날은 규칙 선택기가 그날을 다시 짜요 (week.build_day)
                # quality(하루의 "흠" 점수: 채소 없는 끼니, 메뉴가 많은 끼니, 점심·저녁 겹침, 또 나온 메뉴)와
                #   polish(다 짠 하루에서 메뉴 한두 개를 바꿔 흠을 고쳐요. 목표·알레르기·고정 끼니는 그대로, 새 재료는 1가지까지).
                #   하루를 견줄 때는 언제나 목표가 먼저, 그다음이 흠이에요 (week.day_score, 2026-12-25)
                #   AI에게는 끼니마다 채울 열량·단백질 몫을 서버가 계산해서 알려 줘요 (llm_prompt.slot_targets)
                # daily(미리 정한 3일 식단: "먹고 기록" 끼니(기본 아침)는 몫만 비워 두고 짜지 않아요. 기록해도 그날 메뉴는 그대로, 단백질 간식 권고만.
                #   짜 준 끼니를 안 먹으면 내일부터만 남은 재료 먼저 다시 짜요)
                #   "먹고 기록" 끼니가 많아도 짜는 끼니에 단백질이 몰리지 않게 나눠요 (daily.planning_logs, 몫의 1.25배까지, 2027-01-01)
                #   밖에서 먹은 끼니(plan_meals.off_plan)는 장보기에 새로 살 재료를 더하지 않아요
                # 속도(2026-12-25): 무료 서버는 CPU가 아주 작아 계산 1초가 기다림 10초쯤 돼요. 그래서 SCIP 절단면을 끄고(optimizer.SCIP_PARAMS),
                #   단백질을 못 맞추는 후보는 바로 넘어가고(need_protein), 메뉴 하나만 보고 정해지는 값은 메뉴에 기억해요(types.per_dish.
                #   그래서 Dish를 바꿔 복사할 때는 __dict__ 말고 dataclasses.replace를 써요).
                #   카탈로그는 기억해 두고, 표 내용의 지문이 바뀌면 바로 다시 읽어요 (catalog.CATALOG_TABLES. _load가 읽는 표를 늘리면 여기에도 더해요)
    food_prices.py, food_prices.csv  # 재료 값(장보기 이름 → 100g에 몇 원, 2027-01-02). 식단표 끼니의 "재료비 약 3,400원"과 장보기 "다 사면 약 …원"에만 쓰고
                     #   식단을 고르는 데는 안 써요. 값을 모르는 재료는 지어내지 않고 이름을 알려요("부추 빼고"). 많이 모르면(무게 25% 넘게) 금액을 안 보여줘요.
                     #   값은 공공데이터 가운데 값. 상품 짝과 무게는 사람이 data/price_map.csv에 적고 scripts/build_food_prices로 다시 만들어요
    community_text.py  # 게시판 글 거르기 (욕설·광고·링크·전화번호·굶기와 약 정보). api/community.py, services/community.py, models/community.py
                     # 이야기(게시판·동네 맛집, 2027-01-02): 별명으로만 보이고 user_id는 응답에 없어요. 글에 사진은 못 넣어요.
                     #   서로 다른 3명이 신고하면 자동으로 가려지고, 운영자(환경변수 ADMIN_KAKAO_IDS의 카카오 회원번호)가 앱의 "신고 보기"에서
                     #   괜찮아요·숨기기·글쓰기 막기를 눌러요. COMMUNITY_ENABLED=false면 게시판을 닫아요
    videos/     # 요리 영상: youtube(Data API v3 연결, 키는 X-Goog-Api-Key 헤더), keys(메뉴 이름 → 검색어, 꾸밈말만 빼요),
                # picker(후보 거르기·점수), sync(미리 찾은 후보 seed_videos.csv를 공식 API로 확인해 붙이고, 없으면 메뉴마다 따로 검색, 점검·고정. 검색은 하루 100번 제한이라 90번까지. 비슷한 메뉴끼리 묶지 않아요.
                #   메뉴 이름에 든 재료가 제목에 없으면 다른 요리로 봐요(picker.missing_food). 틀린 영상보다 영상 없이 순서 글만 있는 쪽이 나아요, 2026-12-25)
    legal/      # 이용약관·개인정보처리방침 HTML. /legal/terms, /legal/privacy로 보여줘요 (운영자·문의처는 LEGAL_* 환경변수)
    auth/providers.py  # 카카오(토큰 정보 + 앱 ID 확인)·Apple(JWKS) 토큰 확인
    services/   # plans(만들던 서버가 꺼져 멈춘 식단은 2분 뒤 실패로 끝내고 횟수를 돌려줘요), taste, revenuecat(구독과 7일 체험권: 계정마다 한 번, 카드 없이 POST /v1/me/trial, 끝나면 저절로 무료. 체험 중 사진 찾기는 하루 10장), usage, photo(PHOTO_LLM_MODEL로 사진만 큰 모델, 2026-12-24 Sonnet로 정확도 확인. 사진 → Claude는 음식 이름·찾을 이름·양 단계·위치만, 영양은 DB 값. 사진은 저장 안 함, 구독, 횟수 제한 없음),
                # report(주간 리포트·코치 한마디: AI 없이 기록으로 계산. 오늘은 끼니를 다 기록했을 때만 세고, 하루 평균은 끼니를 다 기록한 날로만 내요. 기록이 절반이 안 되면 칭찬·지적을 안 해요), coach(AI 코치 든든이 대화: Claude가 도구 get_today·get_plan_days·find_food로 DB 값을 받아 답해요. 몸 정보·user_id 안 보냄, 알레르기는 음식마다 있음/없음만, 대화는 저장 안 함), ads(보상형 광고: 표 발급, AdMob 서버 측 확인 서명 검사. AD_REWARD_REQUIRED로 켜요)
  alembic/      # 마이그레이션
  scripts/      # import_foods, import_reference, fetch_recipes, parse_recipes,
                # fetch_mafra, parse_mafra, import_own_dishes, import_own_steps, export_review, apply_review, m1_status, eval_engine, eval_shopping, eval_llm, sync_videos, prefill_videos, video_descriptions, read_feedback (`uv run python -m scripts.<이름>`)
  tests/
app/            # Flutter
  lib/core/     # api client, router, auth, ui(theme·공통 위젯·3D 이모지), ads(무료 식단 보상형 광고, 개발 빌드는 테스트 광고), billing(RevenueCat 구독·복원), legal(약관 열기),
                # notify(끼니 기록 알림: 끼니마다 한 번, 버튼 [먹었어요][안 먹었어요][다르게 먹었어요]로 앱을 안 열고 기록.
                #   못 보낸 기록(로그인 시간 1시간이 지난 것 포함)은 기기에 쌓았다가 앱을 열 때 보내요. 알림 글에 메뉴·개인 정보 없음)
                # ads: 보상형(식단 만들기), 탭 아래 배너, 하루 두 번째 손 바꾸기부터 전면 광고. 구독자는 광고 없음
  lib/features/<기능>/  # 화면, 상태, API 호출을 같이 둠. 아래 탭: 식단표(plan) · 요리(cook) · 기록·이야기(diary + community, 위 스위치) · 냉장고·장보기(fridge + shopping, 위 스위치) · 설정(settings)
                # 의견 보내기(settings/feedback_screen.dart, 서버 POST /v1/me/feedback → feedback 표, 2027-01-01). 읽을 때는 PC에서 맨 위 read_feedback.bat
                # 가상 사용자 점검과 실제 사용자 의견 반영 (2027-01-01):
                #   화면 글은 "식단을 짜다" 대신 "만들다"로 써요. 든든이 코치 버튼은 떠다니지 않고 식단표 오른쪽 위(+ 옆)에 있어요
                #   식사 시간(설정, core/notify/meal_times.dart): 30분씩 옮기고, 기록 알림은 밥 먹고 한 시간 뒤. 정하면 끼니 카드에 시각이 보여요
                #   몸무게 기록(weight/, 설정 안): 폰에만, 계정마다 따로(weight_log_<계정>). 로그아웃해도 남고 탈퇴하면 지워요. 서버로 안 보내요.
                #     늘고 준 것을 칭찬·지적하지 않아요. 목표를 계산한 몸무게와 2kg 넘게 다르면 목표 다시 계산을 권해요
                #   외식 메뉴 룰렛(roulette/): 식단표 ⋮ 메뉴와 오늘 맨 아래 카드. 나온 메뉴는 오늘 끼니 기록 화면으로 이어져요
                #   아래 버튼이 없는 화면의 목록 끝은 bottomGap(context)으로 띄워요 (휴대폰 버튼 줄에 글자가 가려져요)
                # 이야기(community/, 2027-01-02): 자유·요리 팁·질문·동네 맛집. 읽기는 바로, 처음 쓸 때 별명과 이용 규칙 동의를 받아요.
                #   글·댓글마다 신고와 "이 사람 글 안 보기"가 있어요 (스토어의 이용자 글 규칙). 팔로우·사진 피드는 없어요
                # 지난 식단(plans)·주간 리포트(report)·기본 재료(fridge/pantry)는 설정 안에. 먹은 음식 사진은 폰에만(plan/meal_photos.dart)
                # 식단에 없는 음식(간식·야식 등, 2026-12-28): 식단표 맨 아래 "음식 더하기"(plan/extra_food_screen.dart). 서버 extra_foods 표에 적고
                #   하루 합계·남은 열량·주간 리포트·AI 코치에 모두 들어가요 (서버 services/extras.py). 그날 메뉴는 안 바뀌어요
                # 체크한 끼니만 먹은 걸로 쳐요 (2026-12-30 사용자 결정). 체크 안 한 끼니는 날이 지나도 합계·연속 기록·주간 리포트에 안 들어가고
                #   카드에 "기록 안 했어요"로 보여요 (어제까지는 뒤늦게 체크할 수 있어요). 단, 냉장고의 남은 재료와 메뉴 쉬는 기간은
                #   "안 먹었어요"를 누른 끼니만 안 먹은 걸로 봐요 (먹고 체크를 깜빡하면 없는 재료로 식단을 짜게 돼서)
                # 기록 탭(diary, 2026-12-25): 먹은 음식 사진을 바둑판으로 모아 봐요. 무료(AI 안 씀)이고 사진·메모는 폰에만 있어요 (서버로 안 보냄).
                #   사진은 식단표의 끼니 카드 "사진 넣기"로 넣고, 기록 탭은 모아 보기만 해요 (오늘 식단이 없을 때만 기록 탭에서 바로 찍어요, 2026-12-26).
                #   식단에 없는 음식(간식 등)은 식단표 맨 아래에서 넣고, 사진만 남겨도 되고, 먹은 음식을 고르면 하루 합계에도 더해요
                #   (id가 0보다 작은 MealPhoto, 더한 음식은 extraIds로 이어서 식단표에서 빼면 사진 기록도 따라가요)
                #   찍은 뒤 [식단대로 먹었어요][다르게 먹었어요]를 눌러야 식단표에 적어요 (말없이 "먹었어요"로 적지 않아요). 다르게 먹었으면 그 화면에서
                #   검색·최근 먹은 것·식단 메뉴 일부·사진에서 찾기(구독은 바로 AI)로 골라요. 고르는 부분은 plan/eaten_rows.dart를 고치기 화면과 같이 써요.
                #   메뉴를 고치면 사진 기록도 따라가요(MealDiary.syncDays). 크게 본 사진에서도 "메뉴 고치기"로 바로 가요
                #   사진은 계정마다 따로 둬요 (meal_photos/u_<계정 번호>/). 로그아웃하면 안 보이고 같은 계정으로 들어오면 다시 보여요.
                #   긴 변 1920px로 보관하고, AI에 보낼 때만 1024px로 줄여요 (plan/photo_shrink.dart). 구글·iCloud 백업에는 안 올려요
                #   공유 그림(share_card.dart)은 인스타그램 세로 비율 4:5. 팔로우·공개 피드는 없어요
                # 다음 식단을 미리 만들면 앞 식단의 어제부터 남은 날을 앞에 이어 보여줘요 (plan_state.dart `_withEarlier`. 어제는 뒤늦게 기록하고 사진 넣으라고 남겨요).
                #   그래서 기록·바꾸기·알림은 plan.id가 아니라 그날의 PlanDay.planId로 보내요
                # 가입(2027-01-01: 성별을 미리 골라 두지 않고, 식단에 넣을 끼니를 같은 화면에서 골라요): 목표 화면에서 저장하면 묻지 않고 바로 첫 식단을 만들어요(/create?quick=1). 덜 중요한 칸은 "더 맞추기"에 접어 둬요. 운동 시간대는 묻지 않아요
                # 최근 먹은 것(plan/recent_meals.dart, 서버 /v1/eaten/recent): 먹고 기록 끼니 카드에서 한 번에, 고치기 화면·검색창에서도 골라요
                # 탭 화면 맨 위는 파란 머리(core/ui/blue_header.dart: BlueHeader, HeaderChip, HeaderTile)
  packages/toss_design_system/  # 토스 스타일 디자인 시스템 (MIT, material_ui에 맞춰 고침)
  lib/core/ui/mascot.dart  # 든든이(파란 밥공기+밥 위 햄 한 장) 위젯. 표정별 3D 렌더 PNG(assets/mascot/)를 보여줌
  tool/mascot3d/render.py  # 든든이 3D 모델(Blender bpy)과 렌더. 표정 PNG와 앱 아이콘을 만듦
  lib/core/ui/emoji.dart  # AppEmoji: 3D 이모지 PNG(assets/emoji/{코드포인트}.png). 토스페이스는 안 써요. 요리 탭 메뉴 아이콘은 features/cook/dish_emoji.dart
  lib/features/cook/cook_detail_screen.dart  # 요리 상세: 재료 부엌 단위 + 그램, 누르면 끝낸 단계로 흐려지는 큰 글씨 순서(cook_steps.dart),
                # 보는 동안 화면이 안 꺼져요 (wakelock_plus)
  lib/features/cook/dish_video.dart  # 요리 영상: 썸네일 → 누르면 그 자리에서 유튜브 플레이어(youtube_player_iframe), "영상이 이상해요" 신고
  lib/core/ui/did_you_know.dart  # 기다리는 화면의 "알고 계셨나요?" 상식 (건강·보관·요리·음식 이야기. 앱 설명은 넣지 않아요)
  lib/core/ui/text_wrap.dart  # wrapByWords: 한글 문장을 낱말 단위로만 줄바꿈 (Flutter는 글자마다 끊어요)
  tool/emoji3d/render.py  # 3D 이모지 모델(Blender bpy)과 렌더. 새 이모지는 여기에 모델을 더해요
.claude/skills/toss-design/  # 화면 디자인 규칙(토스식). 화면을 만들거나 고칠 때 따라요
data/           # 사람이 고치는 CSV(동의어, 자체 재료, 단위, 구매 단위, 알레르기), raw/(git 제외), review/,
                # seed/catalog.jsonl.gz (메뉴·재료 표만, 개인 데이터 없음. 공개 저장소라 비밀값·사용자 데이터 금지)
scripts/cloud_setup.sh  # 클라우드 세션 준비(PostgreSQL 켜기, 마이그레이션, 카탈로그 넣기). .claude/settings.json의 SessionStart 훅이 불러요
                # 파일별 설명은 data/README.md
```

## 자주 쓰는 명령

서버 (`backend/`에서):

```bash
uv sync                                  # 의존성 설치 (Python 3.12)
cp .env.example .env                     # 처음 한 번
uv run alembic upgrade head              # 마이그레이션
uv run uvicorn app.main:app --reload     # 서버 실행 → http://localhost:8000/health, /docs
uv run pytest                            # 테스트
uv run ruff check . && uv run ruff format --check .   # 린트
uv run alembic revision --autogenerate -m "설명"       # 새 마이그레이션
```

DB (저장소 맨 위에서): `docker compose up -d db`

식약처 데이터 (`backend/`에서, 순서대로). 키는 `backend/.env`의 `MFDS_API_KEY`:

```bash
uv run python -m scripts.download_foods                        # 원재료 CSV 받기 (키 필요 없음)
uv run python -m scripts.download_foods --dataset processed    # 가공식품 CSV 받기
uv run python -m scripts.download_foods --dataset dish         # 음식(외식·가정식 완성 음식) CSV 받기
# 공공데이터포털은 클라우드 세션에서 접속이 끊겨요. PC에선 맨 위 download_food_data.bat (두 CSV를 food_data.zip으로 묶어요)
# 운영 DB(Render)에 넣기: PC에서 맨 위 load_food_data.bat (backend/.env의 PROD_DATABASE_URL). 음식은 1인분을 같은 대표식품명 식품중량 중앙값으로 채워요
uv run python -m scripts.import_log_foods ../data/raw/foods_dish_<날짜>.csv --kind dish   # 기록용 log_foods 넣기 (--kind processed도). 엔진은 안 써요
uv run python -m scripts.import_foods ../data/raw/foods_raw_<날짜>.csv --show-columns   # 열 이름 확인
uv run python -m scripts.import_foods ../data/raw/foods_raw_<날짜>.csv                  # foods 넣기
uv run python -m scripts.build_own_foods ../data/raw/foods_processed_<날짜>.csv        # 가공 재료 중앙값 → own_foods.csv
uv run python -m scripts.import_reference      # data/*.csv 자체 보정 자료
uv run python -m scripts.refresh_allergens --apply  # 알레르기 규칙(app/allergens.py)을 바꾼 뒤 모든 재료에 다시 적용 (더하기만)
uv run python -m scripts.fetch_recipes         # 레시피 API 원본 저장 (반복 호출 금지)
uv run python -m scripts.parse_recipes         # 원본 → draft 메뉴, review/unmatched.csv
uv run python -m scripts.fetch_mafra           # 농식품부 레시피 원본 저장 (MAFRA_API_KEY, 등록한 공인 IP에서만, 반복 호출 금지)
uv run python -m scripts.parse_mafra           # 농식품부 원본 → draft 메뉴(source=mafra), review/unmatched_mafra.csv
uv run python -m scripts.import_own_dishes --apply   # data/own_dishes.csv 직접 작성 메뉴 → draft
uv run python -m scripts.import_own_steps --apply    # data/own_steps.csv 직접 작성·농식품부 메뉴의 만드는 순서 (그 뒤 catalog_seed dump)
uv run python -m scripts.export_review         # 검수 시트 내보내기
uv run python -m scripts.apply_review ../data/review/dishes_X.csv --ingredients ../data/review/dish_ingredients_X.csv          # 미리보기
uv run python -m scripts.apply_review ... --apply                                   # 저장
uv run python -m scripts.m1_status             # 완료 기준 확인
uv run python -m scripts.catalog_seed dump     # 메뉴·재료 표 → data/seed/catalog.jsonl.gz (검수 반영 뒤 다시 내보내기)
uv run python -m scripts.catalog_seed load     # 빈 DB에 메뉴·재료 넣기 (클라우드 세션, 새 DB)
uv run python -m scripts.catalog_seed sync --apply   # 운영 DB처럼 쓰던 DB에 씨앗 파일 맞추기: 새 메뉴 더하기, 검수 끝난 메뉴의 숨김·태그·재료 고침 반영 (draft로 되돌리지 않음, 여러 번 돌려도 같음)
# 운영 DB(Render)에 새 메뉴·재료 알레르기 표시 옮기기: main에 올리면 Render 시작 명령의 sync --apply가 배포 때마다 자동으로 해요.
#   잘 됐는지는 운영 서버 /health의 menus(식단에 쓰는 메뉴 수)로 확인해요. 안 맞으면 PC에서 맨 위 sync_menus.bat (미리보기 → 아무 키 → 저장)
uv run python -m scripts.eval_engine           # M2 완료 기준: 목표 50개 × 7일 식단이 허용 오차 안인 비율 (몇 분 걸려요, --easy는 쉬운 요리 위주)
uv run python -m scripts.eval_shopping         # 장보기 효율(줄 수, 남는 양, 보관 기간)과 다양성(재료당 메뉴, 조리법, 같은 날·연달아 주재료 겹침). 적은 재료로 다양하게가 앱의 강점 (--no-basket은 장바구니 없이)
uv run python -m scripts.eval_shopping --days 3 # 무료 3일 식단으로 재기
uv run python -m scripts.eval_shopping --carry # 다음 식단으로 남은 재료 넘기기 효과 (넘김 vs 안 넘김)
uv run python -m scripts.sync_videos --status              # 요리 영상 붙은 메뉴 수 (YOUTUBE_API_KEY, 키 없이도 됨)
uv run python -m scripts.sync_videos --dry-run --limit 5   # 영상 5개 찾아 보여주기만 (저장 안 함). --dish 이름, --recheck, --pin 이름 --video ID, --unpin 이름
uv run --with yt-dlp python -m scripts.prefill_videos   # 요리 영상 후보를 yt-dlp(비공식)로 미리 찾아 app/videos/seed_videos.csv에 저장 (손으로 한 번, 요청 사이 2초 쉬어요)
                                                        # 서버는 이 후보를 공식 API로 확인해서 재생되는 영상만 붙여요 (검색 하루 100번 제한을 아껴요)
uv run python -m scripts.video_descriptions   # 후보 영상 설명란(재료 줄) → data/raw/video_descriptions.csv. 레시피를 영상에 맞출 때 (PC에선 맨 위 video_descriptions.bat)
uv run python -m scripts.build_food_prices --kca 생필품.csv --at 소매가격.csv --eka 고기.csv   # 재료 값 다시 만들기 (공공데이터포털 15083256 매달, 15087482 일 년에 한 번. 고기.csv는 fetch_meat_prices --end 2026-12 --out 으로 받아요)
uv run python -m scripts.read_feedback --days 30   # 설정의 "의견 보내기"로 받은 글 (읽기만). 운영 DB는 PC에서 맨 위 read_feedback.bat
uv run python -m scripts.eval_llm --model claude-haiku-5-5 --count 20   # M3: 실제 Claude 평가 (돈이 들어요, 손으로만)
```

앱 (`app/`에서):

```bash
flutter pub get
flutter run                                         # 기본 주소: iOS 시뮬레이터 localhost:8000, Android 에뮬레이터 10.0.2.2:8000
flutter run --dart-define=API_BASE_URL=http://192.168.0.10:8000   # 실제 폰
# Windows에서 내 폰 점검: 저장소 맨 위 phone_test.bat (서버를 0.0.0.0으로 켜고, PC 주소를 넣은 디버그 APK를 만들어 USB 폰에 설치)
# 앱 전용 서명키: 저장소 맨 위 make_signing_key.bat (PC에서 한 번. 키는 %USERPROFILE%\mealplan-keys, android/key.properties는 git 제외)
#   key.properties가 있으면 디버그·출시 APK 모두 이 키로 서명해서 카카오 키 해시가 바뀌지 않아요. 없으면(클라우드) 기본 디버그 키
# 카카오 로그인: 빌드할 때 --dart-define=KAKAO_NATIVE_APP_KEY=<네이티브 앱 키> (저장소에 넣지 않아요). 서버는 Render 환경변수 KAKAO_APP_ID로 우리 앱 토큰만 받아요
#   Apple 로그인 버튼은 iPhone에서만 보여요 (Android는 카카오만)
# 결제: --dart-define=REVENUECAT_GOOGLE_KEY=<RevenueCat 공개 SDK 키 goog_...> (없으면 결제 버튼이 "쓸 수 없어요"로 막혀요)
# 내 폰에 줄 점검용 APK: 디버그(263MB)는 받는 데 오래 걸려서 작은 빌드(56MB, 더 빨라요)로 줘요. 서명이 같아서 기존 앱 위에 설치돼요 (2027-01-01)
#   광고는 테스트 광고, 설정의 개발자 모드도 보여요. 64비트 휴대폰 전용
flutter build apk --profile --target-platform android-arm64 --dart-define=API_BASE_URL=... --dart-define=KAKAO_NATIVE_APP_KEY=...
flutter analyze && flutter test
dart format lib test
```

## 작업 방식

- 명세서의 마일스톤 순서(M0 준비 → M1 데이터 → M2 엔진 → M3 AI → M4 API → M5 앱 화면 → M6 결제·출시)대로 한 단계씩 하고, 각 단계 완료 기준을 통과한 뒤 다음으로 가요.
- 변경을 마치기 전에 서버는 `ruff check`, `ruff format --check`, `pytest`, 앱은 `flutter analyze`, `flutter test`를 통과시켜요.
- 테스트에서 Claude API는 FakeLLM으로 바꿔요. 실제 호출 평가는 `scripts/eval_llm.py`로 따로 손으로 실행해요(비용 발생).
- DB 스키마 변경은 항상 Alembic 마이그레이션으로 해요. CI가 `alembic check`로 모델과 마이그레이션이 맞는지 봐요.
- 메뉴는 `check_dish()`(app/ingest/review.py) 검수 기준을 모두 넘어야 reviewed가 돼요. reviewed 메뉴는 다시 파싱해도 덮어쓰지 않아요.
- 검수한 메뉴에는 모두 만드는 순서(`data/own_steps.csv` 등)가 있어야 하고, 순서에 나오는 알레르기 재료는 재료 표에도 있어야 해요 (`tests/test_seed_steps.py`가 씨앗 파일을 검사해요).
- 알레르기는 자동으로 넓게 붙이고 지우지 않아요. 빠뜨리는 쪽보다 더 붙는 쪽이 안전해요.
- 식약처 재료명은 `파_대파_생것`처럼 밑줄로 단계를 나눠요. 매칭은 앞 두 단계를 열쇠로 쓰고, 이름이 비슷해서(유사도·꾸밈말 제거) 맞춘 재료는 `[유사도 확인]`으로 표시돼 사람이 확인하기 전엔 reviewed가 안 돼요.
- 오류 응답 모양은 `{"error": {"code": "...", "message": "..."}}`.

## 복구 지점

- **1인 가구 방향으로 바꾸기 전** (2026-12-23): 커밋 `5eba0b6e2f7054b84c956d72dc7b0e02b1ab58aa`.
  한 끼 구성 줄이기·2인분 만들어 이틀 먹기·밖에서 먹는 끼니 작업 전 상태예요. 새 방향이 별로면 이 커밋 기준으로 엔진 코드를 되돌려요.
  (클라우드 세션에서 태그 푸시가 막혀 GitHub 태그 대신 여기에 적어요.)
