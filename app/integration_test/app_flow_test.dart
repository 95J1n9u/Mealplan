// 명세의 흐름 테스트: 로그인을 가짜로 바꾼 상태에서
// 목표 입력 → 식단 만들기 → 먹은 걸로 고치기 → 장보기 체크.
// 실행: flutter test integration_test -d <기기>
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/fakes.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('처음부터 장보기 체크까지', (tester) async {
    final repo = FakeRepository()..hasPlan = false;
    await pumpApp(tester, ready: false, repo: repo);

    // 안내 → 로그인 → 동의
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('다음'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('시작하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('개발용 로그인 (로컬 서버)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('모두 동의'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동의하고 계속'));
    await tester.pumpAndSettle();

    // 목표 입력
    await tester.enterText(find.widgetWithText(TextField, '열량'), '1800');
    await tester.tap(find.text('저장하고 식단 만들러 가기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('saveProfile:1800'));

    // 식단 만들기
    await tester.tap(find.text('첫 식단 만들기'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '식단 만들기'));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
    expect(find.text('이번 주 식단'), findsOneWidget);

    // 먹은 걸로 고치기
    await tester.tap(find.text('현미밥'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('계획대로 먹었어요'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:101:eaten:null'));
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 장보기 체크
    await tester.tap(find.text('장보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('달걀'));
    await tester.pumpAndSettle();
    expect(repo.checked, {2: true});
  });
}
