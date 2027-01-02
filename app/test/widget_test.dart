import 'package:flutter_test/flutter_test.dart';
import 'package:mealplan/core/api/api_client.dart';
import 'package:mealplan/core/models/models.dart';
import 'package:mealplan/core/storage/local_store.dart';
import 'package:mealplan/core/ui/mascot.dart';
import 'package:mealplan/core/ui/widgets.dart';
import 'package:mealplan/features/profile/macro_calculator.dart';
import 'package:mealplan/features/plan/plan_state.dart';
import 'package:mealplan/features/plan/today_cards.dart';
import 'package:mealplan/features/shopping/share_text.dart';
import 'package:mealplan/features/taste/taste_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

/// 앞 식단(p1)과 지금 식단(p2)을 모두 돌려줘요
class _TwoPlans extends FakeRepository {
  _TwoPlans(this.p2);

  final Map<String, dynamic> p2;

  @override
  Future<(Plan, Map<String, dynamic>)> plan(String id) async =>
      id == 'p2' && !planOffline ? (Plan.fromJson(p2), p2) : super.plan(id);
}

void main() {
  testWidgets('처음 열면 안내 → 로그인 → 동의 → 목표 입력 순서로 가요', (tester) async {
    final (repo, store) = await pumpApp(
      tester,
      ready: false,
      repo: FakeRepository()..hasPlan = false,
    );
    expect(find.textContaining('의학적 조언이 아니에요'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('다음'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('시작하기'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('개발용 로그인 (로컬 서버)'));
    await tester.pumpAndSettle();
    expect(find.text('약관 동의'), findsOneWidget);
    final go = find.widgetWithText(FilledButton, '동의하고 계속');
    expect(tester.widget<FilledButton>(go).onPressed, isNull);
    await tester.tap(find.text('모두 동의'));
    await tester.pumpAndSettle();
    await tester.tap(go);
    await tester.pumpAndSettle();
    expect(repo.consents, {'terms': true, 'privacy': true, 'sensitive': true});

    expect(find.text('목표 입력'), findsOneWidget);
    // 꼭 필요한 것만 묻고, 나머지는 접어 둬요. 운동 시간대는 묻지 않아요.
    await tester.scrollUntilVisible(
      find.text('더 맞추기 (안 골라도 돼요)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('알레르기'), findsOneWidget);
    expect(find.text('싫어하는 재료'), findsNothing);
    expect(find.text('운동 시간대'), findsNothing);
    await tester.tap(find.text('더 맞추기 (안 골라도 돼요)'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('좋아하는 음식 종류'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.scrollUntilVisible(
      find.text('지금 몸 유지하기'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    // 목표를 안 고르면 저장하지 않아요.
    await tester.tap(find.text('저장하고 식단 받기'));
    await tester.pumpAndSettle();
    expect(repo.calls, isNot(contains(startsWith('saveProfile'))));
    await tester.tap(find.text('지금 몸 유지하기'));
    await tester.pump();
    // 성별은 미리 골라 두지 않아요. 안 고르면 저장하지 않고 그 칸을 보여 줘요.
    await tester.tap(find.text('저장하고 식단 받기'));
    await tester.pumpAndSettle();
    expect(find.text('성별을 골라 주세요.'), findsOneWidget);
    expect(repo.calls, isNot(contains(startsWith('saveProfile'))));
    await tester.tap(find.text('남성'));
    await tester.enterText(find.widgetWithText(TextField, '나이'), '28');
    await tester.enterText(find.widgetWithText(TextField, '키'), '175');
    await tester.enterText(find.widgetWithText(TextField, '몸무게'), '72');
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('하루 2310kcal'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('하루 2310kcal'), findsOneWidget);
    // 점심은 밖에서 먹어요: 식단에서 빼고 먹고 기록해요
    await tester.scrollUntilVisible(
      find.widgetWithText(FilterChip, '점심'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.widgetWithText(FilterChip, '점심'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, '점심'));
    await tester.pump();
    await tester.tap(find.text('저장하고 식단 받기'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(repo.calls, contains('saveProfile:2310'));
    // 더 묻지 않고 바로 첫 식단을 만들어요
    expect(repo.calls, contains('createPlan:days3'));
    expect(find.text('알고 계셨나요?'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(repo.profile!.goalType, 'maintain');
    // 몸 정보는 기기에만 있고 서버로 보내는 값에는 없어요.
    expect(store.getJson(Keys.bodyInfo)!['weight_kg'], 72);
    expect(store.getJson(Keys.mealModes), {
      '아침': 'log',
      '점심': 'log',
      '저녁': 'plan',
    });
    expect(repo.profile!.toJson().keys, isNot(contains('weight_kg')));

    // 입맛 고르기는 가입 때 묻지 않고 바로 식단표로 가요
    expect(find.text('입맛 고르기 1/2'), findsNothing);
    expect(find.text('7일 식단'), findsOneWidget);
  });

  testWidgets('예전 계정(목표 방향 없음)도 목표 → 식단표, 입맛은 식단표 카드로 권해요', (tester) async {
    final (repo, _) = await pumpApp(
      tester,
      profile: const Profile(kcal: 1800, proteinG: 110, carbG: 200, fatG: 55),
      tasteCount: 0,
    );
    expect(find.text('목표 입력'), findsOneWidget);
    // 처음 설정은 몸 정보로 계산해요. 숫자 직접 입력은 없어요.
    expect(find.widgetWithText(TextField, '몸무게'), findsOneWidget);
    expect(find.text('숫자 직접 입력'), findsNothing);
    await tester.tap(find.text('근육 늘리기'));
    await tester.tap(find.text('남성'));
    await tester.enterText(find.widgetWithText(TextField, '나이'), '28');
    await tester.enterText(find.widgetWithText(TextField, '키'), '175');
    await tester.enterText(find.widgetWithText(TextField, '몸무게'), '72');
    await tester.pump();
    await tester.tap(find.text('저장하고 식단 받기'));
    await tester.pumpAndSettle();
    expect(repo.profile!.goalType, 'muscle');
    expect(find.text('입맛 고르기 1/2'), findsNothing);
    expect(find.text('7일 식단'), findsOneWidget);
    // 식단표에서 입맛을 권해요
    await tester.scrollUntilVisible(
      find.text('입맛을 알려 주실래요?'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('1분이면 돼요'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1분이면 돼요'));
    await tester.pumpAndSettle();
    expect(find.text('입맛 고르기 1/2'), findsOneWidget);
    await tester.tap(find.text('입맛 메뉴 1'));
    await tester.tap(find.text('입맛 메뉴 2'));
    await tester.pump();
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다 골랐어요'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('saveTaste:1,2'));
    expect(find.text('입맛을 알려 주실래요?'), findsNothing);
  });

  testWidgets('목표와 입맛을 이미 정한 계정은 바로 식단표로 가요', (tester) async {
    await pumpApp(tester);
    expect(find.text('목표 입력'), findsNothing);
    expect(find.text('입맛 고르기 1/2'), findsNothing);
  });

  testWidgets('든든이 코치 버튼: 처음엔 말풍선, 구독이면 코치 화면으로 가요', (tester) async {
    final repo = FakeRepository()..premium = true;
    final (_, store) = await pumpApp(tester, repo: repo);
    expect(find.text('식단 궁금한 거 물어보세요'), findsOneWidget);
    await tester.tap(find.byTooltip('든든이 코치에게 묻기'));
    await tester.pumpAndSettle();
    expect(find.text('무엇이든 물어보세요'), findsOneWidget);
    expect(store.getBool(Keys.coachTipSeen), isTrue);
  });

  testWidgets('식단표: 끼니 카드와 하루 합계를 보여줘요', (tester) async {
    await pumpApp(tester);
    expect(find.text('7일 식단'), findsOneWidget);
    expect(find.text('아침'), findsOneWidget);
    expect(find.text('현미밥'), findsOneWidget);
    expect(find.text('목표 범위 안'), findsOneWidget);
    expect(find.text('식단 1790 / 목표 1800kcal'), findsOneWidget);
    // 아직 아무것도 안 먹었으면 남은 열량은 목표 그대로예요.
    expect(find.text('1800 kcal'), findsOneWidget);
  });

  testWidgets('식단은 3일만, 아침은 기본으로 먹고 기록해요', (tester) async {
    final repo = FakeRepository()..hasPlan = false;
    await pumpApp(tester, repo: repo);
    await tester.tap(find.text('첫 식단 만들기'));
    await tester.pumpAndSettle();
    expect(find.text('7일'), findsNothing);
    expect(find.text('끼니마다 어떻게 할까요'), findsOneWidget);
    expect(find.text('먹고 기록'), findsWidgets);
  });

  testWidgets('식단이 없으면 첫 식단 만들기를 안내해요', (tester) async {
    final repo = FakeRepository()..hasPlan = false;
    await pumpApp(tester, repo: repo);
    expect(find.text('아직 식단이 없어요'), findsOneWidget);
    await tester.tap(find.text('첫 식단 만들기'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '식단 만들기'));
    await tester.pump();
    expect(repo.calls, contains('createPlan:days3'));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
    expect(find.text('7일 식단'), findsOneWidget);
  });

  testWidgets('무료는 광고를 끝까지 보고 식단을 만들어요', (tester) async {
    final repo = FakeRepository()
      ..hasPlan = false
      ..adRequired = true
      ..adPending = 2;
    final ads = FakeRewardedAds()..earn = false;
    await pumpApp(tester, repo: repo, ads: ads);
    await tester.tap(find.text('첫 식단 만들기'));
    await tester.pumpAndSettle();
    final cta = find.widgetWithText(FilledButton, '광고 보고 식단 만들기');

    // 광고를 중간에 닫으면 만들지 않아요
    await tester.tap(cta);
    await tester.pumpAndSettle();
    expect(find.text('광고를 끝까지 보면 식단을 만들 수 있어요'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('createPlan')), isEmpty);

    // 끝까지 보면 서버 확인을 기다렸다가(ad_pending) 표와 함께 만들어요
    ads.earn = true;
    await tester.tap(cta);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(ads.shown, ['ad-1', 'ad-1']);
    expect(repo.calls, contains('createPlan:days3:ad=ad-1'));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
    expect(find.text('7일 식단'), findsOneWidget);
  });

  testWidgets('밀프렙: 반복할 끼니와 며칠분을 골라 식단을 만들어요', (tester) async {
    final repo = FakeRepository()..hasPlan = false;
    await pumpApp(tester, repo: repo); // 하루 3끼: 아침 0, 점심 1, 저녁 2
    await tester.tap(find.text('첫 식단 만들기'));
    await tester.pumpAndSettle();
    expect(find.text('반복할 끼니'), findsNothing);
    await tester.tap(find.text('밀프렙으로 만들기'));
    await tester.pumpAndSettle();
    expect(find.text('반복할 끼니'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(FilterChip, '저녁'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, '저녁'));
    await tester.ensureVisible(find.text('점심은 도시락으로'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('점심은 도시락으로'));
    expect(find.text('7일분'), findsNothing); // 3일 식단이라 3일분까지
    await tester.ensureVisible(find.text('2일분'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2일분'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilledButton, '식단 만들기'));
    await tester.tap(find.widgetWithText(FilledButton, '식단 만들기'));
    await tester.pump();
    expect(repo.calls, contains('createPlan:days3:prep=1,2x2:lunchbox'));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
  });

  testWidgets('바꾸기 시트: 후보 3개를 보여주고 고르면 바꿔요', (tester) async {
    final (repo, _) = await pumpApp(tester);
    await tester.tap(find.text('현미밥'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('바꾸기').first);
    await tester.pumpAndSettle();
    expect(find.text('두부조림'), findsOneWidget);
    expect(find.text('고등어구이'), findsOneWidget);
    expect(find.text('닭갈비'), findsOneWidget);
    expect(find.text('목표와 조금 차이가 나요'), findsOneWidget);
    await tester.tap(find.text('고등어구이'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('swap:1001:51'));
    expect(find.textContaining('고등어구이(으)로 바꿨어요'), findsOneWidget);
  });

  testWidgets('바꾸기 횟수를 다 쓰면 구독 안내로 보내요', (tester) async {
    final repo = FakeRepository()
      ..alternativesError = const ApiException(
        429,
        'limit_reached',
        '오늘 무료 바꾸기를 다 썼어요',
      );
    await pumpApp(tester, repo: repo);
    await tester.tap(find.text('현미밥'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('바꾸기').first);
    await tester.pumpAndSettle();
    expect(find.text('오늘 무료 바꾸기를 다 썼어요'), findsWidgets);
    await tester.tap(find.text('무제한 바꾸기 알아보기'));
    await tester.pumpAndSettle();
    expect(find.text('프리미엄'), findsOneWidget);
  });

  testWidgets('구독 화면에서 결제하면 프리미엄이 열려요', (tester) async {
    final repo = FakeRepository();
    final billing = FakeBilling(repo)..cancel = true;
    await pumpApp(tester, repo: repo, billing: billing);
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('구독 관리'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('구독 관리'));
    await tester.pumpAndSettle();
    // 스토어 가격을 보여 줘요
    expect(find.text('₩49,000 / 년'), findsOneWidget);
    expect(find.text('월 ₩4,083꼴'), findsOneWidget);

    // 결제 창을 닫으면 아무 알림 없이 그대로예요
    await tester.tap(find.text('연간으로 시작하기'));
    await tester.pumpAndSettle();
    expect(billing.calls, isEmpty);
    expect(repo.premium, isFalse);

    billing.cancel = false;
    await tester.tap(find.text('월간'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('월간으로 시작하기'));
    await tester.pumpAndSettle();
    expect(billing.calls, ['buy:user-1:monthly']);
    await tester.drag(find.byType(ListView).first, const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(find.text('프리미엄 이용 중'), findsWidgets);
  });

  testWidgets('체험권이 있으면 카드 없이 7일 동안 프리미엄을 써요', (tester) async {
    final repo = FakeRepository()..trialAvailable = true;
    final billing = FakeBilling(repo);
    await pumpApp(tester, repo: repo, billing: billing);
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('구독 관리'));
    await tester.pumpAndSettle();
    expect(find.text('7일 무료 체험'), findsOneWidget);
    await tester.tap(find.text('구독 관리'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('7일 무료로 써 보기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('startTrial'));
    expect(billing.calls, isEmpty);
    expect(find.text('체험 7일 남음'), findsOneWidget);

    // 체험 중에도 구독할 수 있어요
    await tester.tap(find.text('구독 관리'));
    await tester.pumpAndSettle();
    expect(find.text('7일 무료로 써 보기'), findsNothing);
    await tester.tap(find.text('연간으로 시작하기'));
    await tester.pumpAndSettle();
    expect(billing.calls, ['buy:user-1:yearly']);
  });

  testWidgets('구매 복원은 스토어 구매를 가져와 서버에 다시 확인해요', (tester) async {
    final repo = FakeRepository();
    final billing = FakeBilling(repo);
    await pumpApp(tester, repo: repo, billing: billing);
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('약관 및 정보'), 200);
    await tester.tap(find.text('구매 복원'));
    await tester.pumpAndSettle();
    expect(billing.calls, ['restore:user-1']);
    expect(find.text('복원할 구독이 없어요.'), findsOneWidget);
  });

  testWidgets('다르게 먹었어요: 편의점 메뉴를 골라 기록해요', (tester) async {
    final (repo, _) = await pumpApp(tester);
    await tester.tap(find.text('현미밥'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다르게 먹었어요'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('메뉴 검색'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '샌드위치');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('편의점 샌드위치'));
    await tester.pumpAndSettle();
    expect(find.text('편의점·가공식품'), findsNothing);
    await tester.tap(find.text('이걸로 기록하기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:101:eaten:3'));
    // 확인 창 없이 아래 알림만 보여 주고 돌아와요
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('먹은 걸로 기록했어요.'), findsOneWidget);
  });

  Map<String, dynamic> planWithLogBreakfast() {
    final plan = planJson();
    final meal = ((plan['days'] as List).first as Map)['meals'][0] as Map;
    meal['state'] = 'log';
    meal['items'] = <dynamic>[];
    return plan;
  }

  const recent = [
    RecentMeal(
      label: '아침',
      items: [
        RecentItem(
          dishId: 9,
          name: '달걀 샌드위치',
          portion: 1,
          nutrition: Nutrition(kcal: 420, proteinG: 20, carbG: 40, fatG: 15),
        ),
        RecentItem(
          dishId: null,
          name: '그릭요거트',
          portion: 1,
          nutrition: Nutrition(kcal: 150, proteinG: 12, carbG: 8, fatG: 6),
        ),
      ],
    ),
  ];

  testWidgets('먹고 기록: 최근 먹은 것을 누르면 한 번에 기록하고 되돌릴 수 있어요', (tester) async {
    final repo = FakeRepository()
      ..planData = planWithLogBreakfast()
      ..recent = recent;
    await pumpApp(tester, repo: repo);
    expect(find.text('570kcal'), findsOneWidget);
    await tester.tap(find.text('달걀 샌드위치, 그릭요거트'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:101:eaten:2'));
    expect(find.text('달걀 샌드위치, 그릭요거트'), findsNothing);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:101:log:0'));
    expect(find.text('먹은 메뉴 고르기'), findsOneWidget);
  });

  testWidgets('다르게 먹었어요: 최근 먹은 것을 고르면 짜 준 메뉴 대신 담겨요', (tester) async {
    final repo = FakeRepository()..recent = recent;
    await pumpApp(tester, repo: repo);
    await tester.tap(find.text('다르게 먹었어요'));
    await tester.pumpAndSettle();
    expect(find.text('현미밥'), findsOneWidget);
    await tester.ensureVisible(find.text('달걀 샌드위치, 그릭요거트'));
    await tester.tap(find.text('달걀 샌드위치, 그릭요거트'));
    await tester.pumpAndSettle();
    expect(find.text('현미밥'), findsNothing);
    expect(find.text('그릭요거트'), findsOneWidget);
    // 검색창은 찾기 전에 최근 먹은 메뉴를 하나씩 보여줘요
    await tester.ensureVisible(find.text('메뉴 검색'));
    await tester.tap(find.text('메뉴 검색'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('그릭요거트').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('이걸로 기록하기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:101:eaten:3'));
  });

  testWidgets('첫 식단 만들기가 실패하면 뒤로 눌러 식단표로 갈 수 있어요', (tester) async {
    final repo = FakeRepository()
      ..hasPlan = false
      ..createError = const ApiException(500, 'server', '서버 오류');
    await pumpApp(
      tester,
      repo: repo,
      profile: const Profile(kcal: 1800, proteinG: 110, carbG: 200, fatG: 55),
    );
    await tester.tap(find.text('지금 몸 유지하기'));
    await tester.tap(find.text('여성'));
    await tester.enterText(find.widgetWithText(TextField, '나이'), '28');
    await tester.enterText(find.widgetWithText(TextField, '키'), '175');
    await tester.enterText(find.widgetWithText(TextField, '몸무게'), '72');
    await tester.pump();
    await tester.tap(find.text('저장하고 식단 받기'));
    await tester.pumpAndSettle();
    expect(find.text('어떤 식단을 만들까요?'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('아직 식단이 없어요'), findsOneWidget);
  });

  testWidgets('저장한 식단: 지우면 목록과 식단표에서 사라져요', (tester) async {
    final (repo, store) = await pumpApp(tester);
    expect(store.getString(Keys.currentPlanId), 'p1');
    await tester.tap(find.text('설정').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('지난 식단'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('식단 지우기'));
    await tester.pumpAndSettle();
    expect(find.text('식단을 지울까요?'), findsOneWidget);
    await tester.tap(find.text('지우기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('deletePlan:p1'));
    expect(store.getString(Keys.currentPlanId), isNull);
    expect(find.text('아직 만든 식단이 없어요.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('식단표'));
    await tester.pumpAndSettle();
    expect(find.text('아직 식단이 없어요'), findsOneWidget);
  });

  testWidgets('식단표에서 바로 지우면 빈 화면으로 돌아가요', (tester) async {
    final (repo, store) = await pumpApp(tester);
    await tester.tap(find.byTooltip('더 보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 식단 지우기'));
    await tester.pumpAndSettle();
    expect(find.text('식단을 지울까요?'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(repo.calls, isNot(contains('deletePlan:p1')));
    await tester.tap(find.byTooltip('더 보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 식단 지우기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('지우기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('deletePlan:p1'));
    expect(store.getString(Keys.currentPlanId), isNull);
    expect(find.text('아직 식단이 없어요'), findsOneWidget);
  });

  testWidgets('쉬운 요리 위주는 기본으로 켜져 있고 끌 수 있어요', (tester) async {
    final repo = FakeRepository()..hasPlan = false;
    await pumpApp(tester, repo: repo);
    await tester.tap(find.text('첫 식단 만들기'));
    await tester.pumpAndSettle();
    final easy = find.widgetWithText(SwitchListTile, '만들기 쉬운 요리 위주로');
    expect(tester.widget<SwitchListTile>(easy).value, isTrue);
    await tester.tap(easy);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilledButton, '식단 만들기'));
    await tester.tap(find.widgetWithText(FilledButton, '식단 만들기'));
    await tester.pump();
    expect(repo.calls, contains('createPlan:days3:notEasy'));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
  });

  testWidgets('식단표에서 동그라미를 누르면 먹은 걸로 기록하고 되돌릴 수 있어요', (tester) async {
    final repo = FakeRepository()..carryOnUpdate = false;
    await pumpApp(tester, repo: repo);
    // 밥은 생활 단위에 그램을 곁들여 보여요.
    expect(find.textContaining('즉석밥 1개'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('아침 먹었어요'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:101:eaten:null'));
    expect(find.text('1/3끼 기록'), findsOneWidget);
    expect(find.text('되돌리기'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:101:planned:null'));
    expect(find.text('0/3끼 기록'), findsOneWidget);
  });

  testWidgets('하루 합계는 눌러야 자세히 펼쳐져요', (tester) async {
    await pumpApp(tester);
    expect(find.byType(TargetBars), findsNothing);
    await tester.tap(find.text('0/3끼 기록'));
    await tester.pumpAndSettle();
    expect(find.byType(TargetBars), findsOneWidget);
  });

  testWidgets('기록 알림 안내: 받기를 누르면 켜지고 다시 묻지 않아요', (tester) async {
    final reminders = FakeReminders();
    final (_, store) = await pumpApp(tester, reminders: reminders);
    // 끼니 카드를 가리지 않게 맨 아래에 있어요
    await tester.drag(find.text('아침').first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.textContaining('기록 알림을 받을까요?'), findsOneWidget);
    await tester.tap(find.text('받기'));
    await tester.pumpAndSettle();
    expect(reminders.on, isTrue);
    expect(store.getBool(Keys.mealReminders), isTrue);
    expect(find.textContaining('기록 알림을 받을까요?'), findsNothing);
  });

  testWidgets('설정에서 기록 알림을 끄고 켤 수 있어요', (tester) async {
    final reminders = FakeReminders();
    await pumpApp(tester, reminders: reminders);
    await tester.tap(find.text('설정').last);
    await tester.pumpAndSettle();
    final sw = find.descendant(
      of: find
          .ancestor(of: find.text('끼니 기록 알림'), matching: find.byType(Row))
          .first,
      matching: find.byType(Switch),
    );
    await tester.scrollUntilVisible(sw, 200);
    expect(tester.widget<Switch>(sw).value, isFalse);
    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(reminders.on, isTrue);
    expect(tester.widget<Switch>(sw).value, isTrue);
    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(reminders.on, isFalse);
  });

  test('장보기 공유 글: 안 산 것만 진열대별로', () {
    final w = ShoppingList.fromJson(shoppingJson()).weeks.first;
    final text = shoppingShareText(w);
    expect(text, startsWith('잇츠플랜 장보기 목록'));
    expect(text, contains('[정육·계란]'));
    expect(text, contains('□ 닭가슴살'));
    expect(text, isNot(contains('돼지고기 앞다리'))); // 이미 체크한 것
  });

  testWidgets('오늘 탭 맨 위 다음 끼니: 먹었어요를 누르면 다음 끼니로 넘어가요', (tester) async {
    final repo = FakeRepository()..carryOnUpdate = false;
    await pumpApp(tester, repo: repo);
    // 지금 먹을 끼니(아침)에만 다르게 먹었어요·안 먹었어요가 있어요.
    expect(find.text('다르게 먹었어요'), findsOneWidget);
    // 동그라미 한 번이면 먹은 걸로 기록돼요.
    await tester.tap(find.bySemanticsLabel('아침 먹었어요'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:101:eaten:null'));
    expect(find.text(' · 먹었어요'), findsOneWidget);
    // 다음 끼니로 넘어가서 고치는 글자는 여전히 하나예요.
    expect(find.text('다르게 먹었어요'), findsOneWidget);
  });

  testWidgets('끼니 카드에는 열량을 한 번만 적어요', (tester) async {
    await pumpApp(tester);
    // 점심 카드: 오른쪽 위에 한 번. 아래 줄은 탄단지만
    expect(find.text('650kcal'), findsOneWidget);
  });

  testWidgets('안 먹었어요는 식단을 다시 짜기 전에 물어봐요', (tester) async {
    final (repo, _) = await pumpApp(tester);
    await tester.tap(find.text('안 먹었어요'));
    await tester.pumpAndSettle();
    expect(find.text('아침은 안 먹은 걸로 할까요?'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('updateMeal')), isEmpty);

    await tester.tap(find.text('안 먹었어요'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '안 먹었어요'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:101:skipped:null'));
  });

  testWidgets('식단 마지막 날에는 다시 짤 날이 없어서 묻지 않아요', (tester) async {
    final (repo, _) = await pumpApp(tester, now: DateTime(2026, 12, 15, 9));
    await tester.ensureVisible(find.text('안 먹었어요'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('안 먹었어요'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:201:skipped:null'));
  });

  testWidgets('아직 오지 않은 날의 끼니는 먹었어요를 누를 수 없어요', (tester) async {
    final (repo, _) = await pumpApp(tester, now: DateTime(2026, 12, 13, 9));
    await tester.tap(find.text('현미밥'));
    await tester.pumpAndSettle();
    expect(find.text('다르게 먹을래요'), findsOneWidget);
    expect(find.text('안 먹을래요'), findsOneWidget);
    await tester.tap(find.text('먹었어요는 그날부터 누를 수 있어요'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('updateMeal')), isEmpty);
  });

  test('처음 보여 줄 날: 오늘, 시작 전이면 첫날, 끝난 식단이면 마지막 날', () {
    final plan = Plan.fromJson(planJson()); // 12/14, 12/15
    expect(initialDayIndex(plan, DateTime(2026, 12, 13, 9)), 0);
    expect(initialDayIndex(plan, DateTime(2026, 12, 15, 9)), 1);
    expect(initialDayIndex(plan, DateTime(2026, 12, 20, 9)), 1);
  });

  testWidgets('로그아웃은 한 번 물어봐요', (tester) async {
    final (repo, _) = await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('로그아웃'), 200);
    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    expect(find.text('로그아웃할까요?'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(repo.loggedIn, isTrue);
    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '로그아웃'));
    await tester.pumpAndSettle();
    expect(repo.loggedIn, isFalse);
  });

  testWidgets('오늘 끼니를 다 기록하면 연속 기록을 알려줘요', (tester) async {
    final repo = FakeRepository()..carryOnUpdate = false;
    final memory = MemoryStore();
    await memory.setJson(Keys.recordDays, {
      'days': ['2026-12-12', '2026-12-13'],
    });
    await pumpApp(tester, repo: repo, memory: memory);
    expect(find.text('2일 연속'), findsOneWidget);
    for (final label in ['아침', '점심', '저녁']) {
      final eat = find.bySemanticsLabel('$label 먹었어요');
      await tester.ensureVisible(eat);
      await tester.pumpAndSettle();
      await tester.tap(eat);
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(
      find.text('오늘 기록 끝!'),
      -300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('오늘 기록 끝!'), findsOneWidget);
    expect(find.textContaining('3일째 빠짐없이'), findsOneWidget);
    expect(
      memory.getJson(Keys.recordDays)!['days'],
      containsAll(['2026-12-14']),
    );
  });

  test('연속 기록: 오늘을 아직 안 끝냈으면 어제부터 세요', () {
    final now = DateTime(2026, 12, 14, 9);
    expect(streakDays({'2026-12-12', '2026-12-13'}, now), 2);
    expect(streakDays({'2026-12-12', '2026-12-14'}, now), 1);
    expect(streakDays({'2026-12-11'}, now), 0);
  });

  testWidgets('식단 마지막 날: 리포트와 남은 재료로 이어서 만들기', (tester) async {
    final (repo, _) = await pumpApp(tester, now: DateTime(2026, 12, 15, 20));
    expect(find.text('오늘이 식단 마지막 날이에요'), findsOneWidget);
    // 낱말 단위 줄바꿈용 보이지 않는 글자(U+2060, U+00A0)를 빼고 봐요.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Text &&
            (w.data ?? '')
                .replaceAll('\u2060', '')
                .replaceAll('\u00A0', ' ')
                .contains('돼지고기 앞다리 400g, 양파 150g'),
      ),
      findsOneWidget,
    );
    expect(repo.calls, contains('nextLeftovers:p1'));
    await tester.tap(find.text('설정을 바꿔서 만들기'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, '식단 만들기'), findsOneWidget);
  });

  testWidgets('식단 마지막 날: 한 번 눌러 다음 3일 식단을 바로 만들어요', (tester) async {
    final (repo, _) = await pumpApp(tester, now: DateTime(2026, 12, 15, 20));
    await tester.tap(find.text('다음 3일 식단 바로 만들기'));
    await tester.pump();
    await tester.pump();
    // 설정 화면 없이 바로 만드는 중이에요
    expect(find.widgetWithText(FilledButton, '식단 만들기'), findsNothing);
    expect(repo.calls, contains(startsWith('createPlan:days3')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('바로 만들기: 하루 2끼면 점심도 앱이 짜요', (tester) async {
    final (repo, _) = await pumpApp(
      tester,
      now: DateTime(2026, 12, 15, 20),
      profile: const Profile(
        kcal: 1800,
        proteinG: 110,
        carbG: 200,
        fatG: 55,
        goalType: 'maintain',
        mealsPerDay: 2,
      ),
    );
    await tester.tap(find.text('다음 3일 식단 바로 만들기'));
    await tester.pump();
    await tester.pump();
    expect(repo.logSlots, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('바로 만들기: 광고가 필요하면 광고부터 보여줘요', (tester) async {
    final ads = FakeRewardedAds();
    final (repo, _) = await pumpApp(
      tester,
      now: DateTime(2026, 12, 15, 20),
      repo: FakeRepository()..adRequired = true,
      ads: ads,
    );
    await tester.tap(find.text('다음 3일 식단 바로 만들기'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(ads.shown, ['ad-1']);
    expect(repo.calls, contains('createPlan:days3:ad=ad-1'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('마지막 날 다음 식단을 만들어도 오늘 끼니·알림·기록은 그대로예요', (tester) async {
    final repo = FakeRepository()
      ..nextPlan = {
        ...planJson(),
        'id': 'p2',
        'period': 'days3',
        'start_date': '2026-12-16',
        'days': [
          dayJson('2026-12-16', 300),
          dayJson('2026-12-17', 400),
          dayJson('2026-12-18', 500),
        ],
      };
    final reminders = FakeReminders();
    final memory = MemoryStore();
    await memory.setBool(Keys.mealReminders, true);
    await pumpApp(
      tester,
      repo: repo,
      reminders: reminders,
      memory: memory,
      now: DateTime(2026, 12, 15, 9),
    );
    await tester.tap(find.text('다음 3일 식단 바로 만들기'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    // 오늘이 열려 있고, 그 뒤로 새 식단 3일이 이어져요
    expect(find.text('3일 식단'), findsOneWidget);
    expect(find.text('오늘'), findsOneWidget);
    for (final d in ['15', '16', '17', '18']) {
      expect(find.text(d), findsOneWidget);
    }
    expect(find.textContaining('이어 붙였어요'), findsOneWidget);
    // 어제도 남아 있어서 뒤늦게 기록하거나 사진을 넣을 수 있어요
    expect(find.text('14'), findsOneWidget);
    // 이미 다음 식단이 있으니 또 만들라고 하지 않아요
    expect(find.text('다음 3일 식단 바로 만들기'), findsNothing);
    // 알림은 오늘 끼니(앞 식단)와 새 식단을 모두 예약해요
    expect(reminders.synced!.days.map((d) => d.planId), [
      'p1',
      'p1',
      'p2',
      'p2',
      'p2',
    ]);
    // 오늘 끼니를 누르면 앞 식단에 기록해요
    await tester.tap(find.bySemanticsLabel('아침 먹었어요'));
    await tester.pumpAndSettle();
    expect(repo.mealPlanIds, ['p1']);

    // 장보기는 새 식단을 보여 주고, 지금 식단으로 바꿔 볼 수 있어요
    await tester.tap(find.text('냉장고·장보기'));
    await tester.pumpAndSettle();
    expect(repo.shoppingPlanIds.last, 'p2');
    expect(find.text('12월 16일 ~ 18일 식단'), findsOneWidget);
    await tester.tap(find.text('지금 식단'));
    await tester.pumpAndSettle();
    expect(repo.shoppingPlanIds.last, 'p1');
    expect(find.text('12월 14일 ~ 15일 식단'), findsOneWidget);
  });

  /// 15일에 끝난 p1 뒤로 16일부터 p2가 이어진 상태로 [now]에 앱을 열어요.
  Future<(FakeRepository, MemoryStore)> openAfterP1(
    WidgetTester tester,
    DateTime now, {
    bool offline = false,
  }) async {
    final memory = MemoryStore();
    final p2 = {
      ...planJson(),
      'id': 'p2',
      'start_date': '2026-12-16',
      'days': [dayJson('2026-12-16', 300), dayJson('2026-12-17', 400)],
    };
    await memory.setString(Keys.currentPlanId, 'p2');
    await memory.setJson(Keys.earlierPlans, {
      'ids': ['p1'],
    });
    await memory.setJson(Keys.planCache('p1'), planJson());
    await memory.setJson(Keys.planCache('p2'), p2);
    return pumpApp(
      tester,
      repo: _TwoPlans(p2)..planOffline = offline,
      memory: memory,
      now: now,
    );
  }

  testWidgets('새 식단이 시작돼도 어제는 남아서 뒤늦게 기록할 수 있어요', (tester) async {
    final (repo, memory) = await openAfterP1(tester, DateTime(2026, 12, 16, 8));
    // 그저께는 빠지고 어제부터 보여요. 열린 날은 오늘이에요
    expect(find.text('14'), findsNothing);
    expect(find.text('15'), findsOneWidget);
    expect(find.text('16'), findsOneWidget);
    expect(memory.getJson(Keys.earlierPlans), {
      'ids': ['p1'],
    });
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    // 체크하지 않고 지나간 끼니는 먹은 걸로 치지 않아요
    expect(find.textContaining('기록 안 했어요'), findsWidgets);
    expect(find.text('0/3끼 기록'), findsOneWidget);
    // 어제 끼니는 끝난 식단(p1)에 기록해요
    await tester.tap(find.bySemanticsLabel('아침 먹었어요'));
    await tester.pumpAndSettle();
    expect(repo.mealPlanIds, ['p1']);
    expect(find.text('1/3끼 기록'), findsOneWidget);
    // 장보기에는 끝난 식단이 안 나와요
    await tester.tap(find.text('냉장고·장보기'));
    await tester.pumpAndSettle();
    expect(find.text('지금 식단'), findsNothing);
  });

  testWidgets('이틀이 지나면 끝난 식단은 빠지고 새 식단만 보여요', (tester) async {
    final (_, memory) = await openAfterP1(
      tester,
      DateTime(2026, 12, 17, 8),
      offline: true,
    );
    expect(find.text('15'), findsNothing);
    expect(find.text('16'), findsOneWidget);
    expect(memory.getJson(Keys.earlierPlans), isNull);
  });

  test('하루 합계는 체크한 끼니와 식단에 없는 음식만 세요', () {
    final json = dayJson('2026-12-14', 100);
    final planned = PlanDay.fromJson(json);
    expect(eatenTotals(planned), isNull);
    expect(dayRecorded(planned), isFalse);
    final one = PlanDay.fromJson({
      ...json,
      'meals': [
        {
          ...(json['meals'] as List).first as Map<String, dynamic>,
          'state': 'eaten',
        },
        ...(json['meals'] as List).skip(1),
      ],
    });
    expect(eatenTotals(one)!.kcal, 550);
    expect(dayRecorded(one), isFalse);
    // 안 먹었다고 적은 끼니는 빼고, 식단에 없는 음식은 더해요
    final extra = PlanDay.fromJson({
      ...json,
      'meals': [
        mealJson(101, 0, '아침', [itemJson(1, 1, '현미밥', 300)], state: 'skipped'),
      ],
      'extras': [
        {
          'id': 1,
          'slot_label': '간식',
          'dish_id': null,
          'name': '초코과자',
          'portion': 1,
          'nutrition': n(200, 2, 25, 10),
        },
      ],
    });
    expect(eatenTotals(extra)!.kcal, 200);
    expect(dayRecorded(extra), isTrue);
  });

  testWidgets('설정: 문의 주소가 있을 때만 문의하기를 보여줘요', (tester) async {
    final repo = FakeRepository()..contact = 'help@example.com';
    await pumpApp(tester, repo: repo);
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('문의하기'), 200);
    expect(find.text('문의하기'), findsOneWidget);
  });

  testWidgets('설정: 의견을 적어 보내요. 못 보내면 적은 글이 남아요', (tester) async {
    final repo = FakeRepository()
      ..feedbackError = const ApiException(
        429,
        'limit_reached',
        '오늘은 더 보낼 수 없어요',
      );
    await pumpApp(tester, repo: repo);
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('의견 보내기'), 200);
    await tester.ensureVisible(find.text('의견 보내기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('의견 보내기'));
    await tester.pumpAndSettle();
    // 빈 글은 못 보내요
    final send = find.widgetWithText(FilledButton, '보내기');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.tap(find.text('이런 게 있으면 좋겠어요'));
    await tester.enterText(find.byType(TextField), ' 아침 도시락도 짜 주세요 ');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('오늘은 더 보낼 수 없어요'), findsOneWidget);
    expect(find.text(' 아침 도시락도 짜 주세요 '), findsOneWidget);
    repo.feedbackError = null;
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(repo.feedback, [('idea', '아침 도시락도 짜 주세요')]);
    expect(find.text('의견을 보냈어요. 고마워요.'), findsOneWidget);
    expect(find.text('문의하기'), findsNothing);
    expect(send, findsNothing);
  });

  testWidgets('저장한 식단이 있으면 서버를 기다리지 않고 먼저 보여줘요', (tester) async {
    final repo = FakeRepository()..planOffline = true;
    final memory = MemoryStore();
    await memory.setString(Keys.currentPlanId, 'p1');
    await memory.setJson(Keys.planCache('p1'), planJson());
    await pumpApp(tester, repo: repo, memory: memory);
    expect(find.text('7일 식단'), findsOneWidget);
    expect(repo.planPolls, 1);
    // 서버에 못 닿으면 오프라인 표시로 바꿔요
    expect(find.byType(OfflineBanner), findsOneWidget);
  });

  testWidgets('냉장고: 짐작한 재료, 먼저 쓰기, 다 썼어요 되돌리기', (tester) async {
    final repo = FakeRepository()
      ..fridgeItems = const [
        FridgeItem(
          foodId: 7,
          name: '두부',
          aisleCode: 'tofu',
          plenty: false,
          useFirst: true,
          freezable: false,
        ),
      ];
    await pumpApp(tester, repo: repo);
    await tester.tap(find.text('냉장고·장보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('냉장고').first);
    await tester.pumpAndSettle();
    expect(find.text('두부'), findsOneWidget);
    expect(find.textContaining('먼저 쓰기'), findsOneWidget);
    await tester.tap(find.text('다 썼어요'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('markFridge:7:true'));
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('markFridge:7:false'));
  });

  testWidgets('장보기 목록: 진열대 묶음, 살 단위, 집에 있는지 확인, 체크', (tester) async {
    final (repo, _) = await pumpApp(tester);
    await tester.tap(find.text('냉장고·장보기'));
    await tester.pumpAndSettle();
    expect(find.text('정육·계란'), findsOneWidget);
    // 달걀은 10구·30구 한 판으로 사고, 필요량·남는 양도 개수로 보여줘요.
    expect(find.text('10구'), findsOneWidget);
    expect(find.text('필요 9구 · 남는 양 1구 · 약 6,700원'), findsOneWidget);
    expect(find.text('0 / 2 담음'), findsOneWidget);
    expect(find.text('2개 남음'), findsOneWidget);
    expect(find.text('2개 남았어요'), findsOneWidget);
    // 지난 식단에서 남은 재료는 따로 모이고 담은 개수에서 빠져요.
    expect(find.text('지난 식단에서 남은 재료'), findsOneWidget);
    expect(find.text('12월 20일까지 · 이번 식단에 300g 써요'), findsOneWidget);
    expect(find.textContaining('늦게 먹을 양은 산 날 냉동'), findsOneWidget);
    await tester.tap(find.text('닭가슴살'));
    await tester.pumpAndSettle();
    expect(repo.checked, {1: true});
    expect(find.text('1 / 2 담음'), findsOneWidget);
    expect(find.text('1개 남음'), findsOneWidget);
    // 조금만 쓰는 재료는 진열대 안에서 "집에 있나요?"로 묻고, 담은 개수에서 빠져요.
    expect(find.text('쪽파'), findsOneWidget);
    expect(find.text('집에 있나요?'), findsOneWidget);
    // 담은 것은 그 자리에 남아 회색·줄 긋기로 바뀌어요 (아래로 옮기지 않아요).
    expect(find.text('닭가슴살'), findsOneWidget);
    expect(find.textContaining('담은 것'), findsNothing);
    final style = tester.widget<Text>(find.text('닭가슴살')).style!;
    expect(style.decoration, TextDecoration.lineThrough);
    await tester.scrollUntilVisible(find.text('집에 있는지 확인'), 200);
    expect(find.text('집에 있는지 확인'), findsOneWidget);
  });

  testWidgets('요리 탭: 지금 만들 요리와 재료를 보여줘요', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('요리'));
    await tester.pumpAndSettle();
    expect(find.text('지금 만들 요리 · 아침'), findsOneWidget);
    expect(find.text('요리 영상은 준비 중이에요'), findsOneWidget);
    await tester.tap(find.text('재료 보고 만들기'));
    await tester.pumpAndSettle();
    expect(find.text('재료'), findsOneWidget);
    expect(find.text('달걀'), findsOneWidget);
    expect(find.text('0/1 준비'), findsOneWidget);
    await tester.tap(find.text('달걀'));
    await tester.pumpAndSettle();
    expect(find.text('1/1 준비'), findsOneWidget);
  });

  testWidgets('요리 탭: 요리 영상과 "영상이 이상해요" 신고', (tester) async {
    final repo = FakeRepository()
      ..videos = {
        for (var id = 0; id < 200; id++)
          id: const DishVideo(
            youtubeId: 'abcdefghijk',
            title: '계란말이 쉽게 만드는 법',
            channel: '테스트 요리 채널',
          ),
      };
    await pumpApp(tester, repo: repo);
    await tester.tap(find.text('요리'));
    await tester.pumpAndSettle();
    expect(find.text('요리 영상은 준비 중이에요'), findsNothing);
    expect(find.text('계란말이 쉽게 만드는 법'), findsOneWidget);
    expect(find.text('테스트 요리 채널'), findsOneWidget);
    await tester.tap(find.text('영상이 이상해요'));
    await tester.pumpAndSettle();
    expect(find.text('다른 영상으로 바꿀까요?'), findsOneWidget);
    await tester.tap(find.text('바꿔 주세요'));
    await tester.pumpAndSettle();
    expect(repo.videoReported, hasLength(1));
    expect(find.text('요리 영상은 준비 중이에요'), findsOneWidget);
    expect(find.textContaining('다른 영상을 찾아 둘게요'), findsOneWidget);
  });

  test('메뉴 상세: 영상이 없으면 null, 있으면 썸네일 주소', () {
    final base = {
      'id': 1,
      'name': '김치찌개',
      'slot_role': 'soup',
      'per_serving': {'kcal': 300, 'protein_g': 20, 'carb_g': 10, 'fat_g': 15},
      'allergens': <String>[],
      'ingredients': <Object>[],
    };
    expect(DishDetail.fromJson({...base, 'video': null}).video, isNull);
    final v = DishDetail.fromJson({
      ...base,
      'video': {'youtube_id': 'abc', 'title': 't', 'channel': 'c'},
    }).video!;
    expect(v.thumbnailUrl, 'https://i.ytimg.com/vi/abc/hqdefault.jpg');
    expect(v.watchUrl, 'https://www.youtube.com/watch?v=abc');
  });

  test('계산 도우미: 열량 하한과 단백질 계산', () {
    final t = calculateTargets(
      sex: Sex.male,
      age: 28,
      heightCm: 175,
      weightKg: 72,
      activity: Activity.moderate,
      goal: Goal.diet,
    );
    expect(t.proteinG, 115);
    expect(t.kcal, inInclusiveRange(2100, 2300));
    final low = calculateTargets(
      sex: Sex.female,
      age: 60,
      heightCm: 150,
      weightKg: 40,
      activity: Activity.low,
      goal: Goal.diet,
    );
    expect(low.kcal, greaterThanOrEqualTo(minKcal));
    // 방향에 따라 열량이 늘어요: 감량 < 유지 < 근력
    final kcals = [
      for (final g in Goal.values)
        calculateTargets(
          sex: Sex.male,
          age: 28,
          heightCm: 175,
          weightKg: 72,
          activity: Activity.moderate,
          goal: g,
        ).kcal,
    ];
    expect(kcals, [...kcals]..sort());
    expect(Goal.fromKey('muscle'), Goal.muscle);
    expect(Goal.fromKey(null), isNull);
    const body = BodyInfo(
      sex: Sex.female,
      age: 30,
      heightCm: 162,
      weightKg: 55,
      activity: Activity.light,
    );
    final back = BodyInfo.fromJson(body.toJson())!;
    expect(back.targets(Goal.maintain).kcal, body.targets(Goal.maintain).kcal);
    expect(BodyInfo.fromJson({'sex': 'x'}), isNull);
  });

  test('입맛 카드: 누를 때마다 좋아요 → 별로예요 → 안 고름', () {
    expect(nextVote(TasteVote.none), TasteVote.like);
    expect(nextVote(TasteVote.like), TasteVote.dislike);
    expect(nextVote(TasteVote.dislike), TasteVote.none);
  });

  test('하루 합계 막대: 목표면 꽉 차고, 덜 먹으면 덜 차요', () {
    expect(targetFill(2000, 2000), 1.0);
    expect(targetFill(1000, 2000), 0.5);
    expect(targetFill(2600, 2000), 1.0);
    expect(targetFill(100, 0), 0.0);
  });

  test('깡충 뛰는 든든이: 웅크림 → 팔 들고 뜀 → 내려앉음 → 쉼', () {
    final crouch = hopPose(0.1);
    expect(crouch.height, 0);
    expect(crouch.scaleY, lessThan(1));
    expect(crouch.armsUp, isFalse);
    final top = hopPose(0.38);
    expect(top.height, greaterThan(0.95));
    expect(top.armsUp, isTrue);
    expect(hopPose(0.7).scaleY, lessThan(1));
    final rest = hopPose(0.9);
    expect((rest.height, rest.scaleX, rest.scaleY), (0, 1, 1));
  });
}
