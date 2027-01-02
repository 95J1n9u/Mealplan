import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/core/models/models.dart';
import 'package:mealplan/core/ui/text_wrap.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('끼니에는 재료비가, 장보기에는 다 살 때 금액이 보여요', (tester) async {
    await pumpApp(tester);
    await tester.scrollUntilVisible(
      find.text('재료비 약 3,400원 (부추 빼고)').first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('냉장고·장보기').last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('장보기').at(1));
    await tester.pumpAndSettle();
    expect(find.text(wrapByWords('다 사면 약 23,600원 (닭가슴살 빼고)')), findsOneWidget);
    expect(find.textContaining('약 6,700원'), findsOneWidget);
  });

  test('금액은 쉼표를 넣고, 값을 모르는 재료를 함께 알려요', () {
    expect(wonText(900), '900원');
    expect(wonText(12300), '12,300원');
    expect(wonText(1234500), '1,234,500원');
    expect(const Cost(3400).label, '약 3,400원');
    expect(const Cost(3400, ['부추']).label, '약 3,400원 (부추 빼고)');
    expect(const Cost(3400, ['부추', '가지']).label, '약 3,400원 (부추 등 2가지 빼고)');
    expect(Cost.fromJson({'cost_won': null}), isNull);
    expect(Cost.fromJson({}), isNull);
    final c = Cost.fromJson({
      'cost_won': 5200,
      'cost_missing': ['아귀'],
    });
    expect(c!.won, 5200);
    expect(c.missing, ['아귀']);
  });
}
