import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/core/models/models.dart';
import 'package:mealplan/features/cook/dish_video.dart';

void main() {
  test('메뉴 상세의 순서 글을 읽어요', () {
    final d = DishDetail.fromJson({
      'id': 1,
      'name': '토마토두루치기',
      'slot_role': 'main',
      'per_serving': {'kcal': 300, 'protein_g': 20, 'carb_g': 10, 'fat_g': 15},
      'steps': ['채소를 썬다.', '볶는다.'],
    });
    expect(d.steps, ['채소를 썬다.', '볶는다.']);
    expect(d.video, isNull);
  });

  testWidgets('영상이 없으면 앞 3단계만 보여주고 나머지는 줄여요', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RecipeSteps(steps: ['하나', '둘', '셋', '넷', '다섯'], max: 3),
        ),
      ),
    );
    expect(find.text('만드는 순서'), findsOneWidget);
    expect(find.text('셋'), findsOneWidget);
    expect(find.text('넷'), findsNothing);
    expect(find.text('나머지 2단계는 메뉴를 눌러 볼 수 있어요'), findsOneWidget);
  });
}
