import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/core/api/repository.dart';
import 'package:mealplan/features/coach/coach_screen.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('코치: 추천 질문을 누르면 묻고, 본 것과 답을 보여줘요', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: CoachScreen()),
      ),
    );
    expect(find.text('무엇이든 물어보세요'), findsOneWidget);
    await tester.tap(find.text('오늘 식단 분석해 줘'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(repo.calls, contains('coach:1'));
    expect(find.text('오늘 식단 분석해 줘'), findsOneWidget); // 내 말풍선
    expect(find.text('오늘 식단과 기록 참고'), findsOneWidget);
    // **굵게** 표시는 글자에서 빠지고 굵게만 보여요
    expect(
      find.textContaining('오늘은 단백질을 조금 더', findRichText: true),
      findsOneWidget,
    );
    // 이어서 물으면 지난 대화도 같이 보내요
    await tester.enterText(find.byType(TextField), '저녁은?');
    await tester.tap(find.byTooltip('보내기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(repo.calls, contains('coach:3'));
  });

  test('굵게 표시 나누기', () {
    const base = TextStyle(fontSize: 10);
    final s = boldSpans('a **b** c', base);
    expect(s.map((e) => e.text), ['a ', 'b', ' c']);
    expect(s[1].style!.fontWeight, FontWeight.w700);
  });
}
