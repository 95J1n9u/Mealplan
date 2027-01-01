import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/features/roulette/roulette_screen.dart';
import 'package:mealplan/features/roulette/roulette_wheel.dart';

import 'support/fakes.dart';

void main() {
  test('돌림판: 고른 칸의 가운데가 맨 위 바늘에서 멈춰요', () {
    for (final n in [1, 2, 3, 8]) {
      for (var i = 0; i < n; i++) {
        // 처음에 맨 위에서 (i+0.5)/n 바퀴 떨어진 칸이 돌아서 맨 위로 와요
        expect(((i + 0.5) / n + stopTurn(i, n)) % 1, closeTo(0, 1e-9));
      }
    }
  });

  test('종류 고르기: 가볍게는 600kcal까지만 나와요', () async {
    final all = await FakeRepository().eatOutMenus();
    expect(rouletteMenus(all, '전체'), hasLength(3));
    expect(rouletteMenus(all, '가볍게').map((m) => m.name), ['쌀국수']);
    expect(rouletteMenus(all, '중식').map((m) => m.name), ['짜장면']);
  });

  testWidgets('외식 메뉴 룰렛: 돌려서 나온 메뉴를 오늘 끼니에 적어요', (tester) async {
    final (repo, _) = await pumpApp(tester);
    await tester.tap(find.byTooltip('더 보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('외식 메뉴 룰렛'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '가볍게'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('돌리기'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('고르는 중…'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('쌀국수 어때요?'), findsOneWidget);
    await tester.tap(find.text('이걸로 먹기'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '점심'));
    await tester.pumpAndSettle();
    // 검색을 열지 않고 고른 메뉴가 담겨 있어요
    expect(find.text('실제로 먹은 것'), findsOneWidget);
    expect(find.text('쌀국수'), findsOneWidget);
    await tester.tap(find.text('이걸로 기록하기'));
    await tester.pumpAndSettle();
    expect(
      repo.calls.where((c) => c.startsWith('updateMeal:')),
      contains(endsWith(':eaten:1')),
    );
  });
}
