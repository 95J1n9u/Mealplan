import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/features/cook/cook_steps.dart';
import 'package:mealplan/features/cook/kitchen_amount.dart';

void main() {
  test('양념은 큰술·작은술로 적어요', () {
    expect(kitchenAmount(17, '큰술', 17), '1큰술');
    expect(kitchenAmount(8.5, '큰술', 17), '반 큰술');
    expect(kitchenAmount(25, '큰술', 17), '1큰술 반');
    expect(kitchenAmount(6, '큰술', 17), '1작은술');
    expect(kitchenAmount(3, '큰술', 17), '반 작은술');
    expect(kitchenAmount(0.1, '큰술', 7), '조금');
  });

  test('재료는 개수나 몇 분의 1로 적고, 너무 작은 조각은 그램만 보여줘요', () {
    expect(kitchenAmount(50, '개', 200), '1/4개');
    expect(kitchenAmount(100, '모', 300), '1/3모');
    expect(kitchenAmount(300, '개', 200), '1개 반');
    expect(kitchenAmount(100, '개', 50), '2개');
    expect(kitchenAmount(5, '쪽', 5), '1쪽');
    expect(kitchenAmount(8, '개', 200), isNull);
    expect(kitchenAmount(120, null, null), isNull);
  });

  testWidgets('만드는 순서: 누른 단계는 끝낸 것으로 세요', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CookSteps(steps: ['썰어요.', '볶아요.']),
          ),
        ),
      ),
    );
    expect(find.text('끝낸 단계를 눌러요'), findsOneWidget);
    await tester.tap(find.text('1'));
    await tester.pump();
    expect(find.text('1/2 완료'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pump();
    expect(find.text('끝낸 단계를 눌러요'), findsOneWidget);
  });
}
