import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/core/notify/meal_times.dart';
import 'package:mealplan/core/storage/local_store.dart';
import 'package:mealplan/features/weight/weight_chart.dart';

import 'support/fakes.dart';

void main() {
  test('식사 시간: 정하지 않으면 예전처럼 9:30·13:30·20:00에 알려요', () {
    const t = MealTimes({});
    final day = DateTime(2027, 1, 2);
    expect(t.reminderAt('아침', day), DateTime(2027, 1, 2, 9, 30));
    expect(t.reminderAt('점심', day), DateTime(2027, 1, 2, 13, 30));
    expect(t.reminderAt('저녁', day), DateTime(2027, 1, 2, 20));
    expect(t.reminderAt('간식', day), isNull);
    expect(t.nextPlanAt(day), DateTime(2027, 1, 2, 20, 30));
    expect(t.labelAt(DateTime(2027, 1, 2, 12, 40)), '점심');
    expect(t.labelAt(DateTime(2027, 1, 2, 23)), '간식');
  });

  test('식사 시간: 고른 시각에 맞추고, 밤늦은 저녁이어도 다음 식단 알림은 그날 와요', () async {
    final store = MemoryStore();
    await MealTimes.load(store).save(store, '저녁', (23, 30));
    final t = MealTimes.load(store);
    final day = DateTime(2027, 1, 2);
    expect(t.chosen('저녁'), (23, 30));
    expect(t.chosen('아침'), isNull);
    expect(t.reminderAt('저녁', day), DateTime(2027, 1, 3, 0, 30));
    expect(t.nextPlanAt(day), DateTime(2027, 1, 2, 23, 30));
  });

  test('몸무게 그래프 눈금: 기록이 다 들어가고 적어도 2kg 폭이에요', () {
    for (final kgs in [
      [72.0, 72.1],
      [70.2, 74.9],
      [55.0, 90.5],
    ]) {
      final t = weightTicks(kgs);
      expect(t.first, lessThanOrEqualTo(kgs.first));
      expect(t.last, greaterThanOrEqualTo(kgs.last));
      expect(t.last - t.first, greaterThanOrEqualTo(2));
      expect(t.length, inInclusiveRange(2, 5));
    }
  });

  testWidgets('몸무게 기록: 적으면 그래프가 생기고, 로그아웃해도 이 계정 것은 남아요', (tester) async {
    final store = MemoryStore();
    await store.setJson(Keys.weightLog('user-1'), {'2026-12-07': 73.5});
    await store.setJson(Keys.bodyInfo, {
      'sex': 'female',
      'age': 30,
      'height_cm': 165,
      'weight_kg': 75,
      'activity': 'light',
    });
    await pumpApp(tester, memory: store);
    await tester.tap(find.text('설정').last);
    await tester.pumpAndSettle();
    expect(find.text('73.5kg'), findsOneWidget);
    await tester.tap(find.text('몸무게 기록'));
    await tester.pumpAndSettle();
    expect(find.text('한 번 더 적으면 그래프가 생겨요.'), findsOneWidget);
    await tester.tap(find.text('몸무게 적기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '5');
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(find.text('30~250kg 사이로 적어 주세요.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '72.4');
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(find.byType(WeightChart), findsOneWidget);
    expect(find.text('12/7보다 1.1kg 줄었어요'), findsOneWidget);
    // 목표를 계산한 몸무게(75kg)와 많이 달라졌으면 다시 계산하라고 알려요
    await tester.tap(find.text('목표 다시 계산하기'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '72.4'), findsOneWidget);

    await store.clearUserData();
    expect(store.getJson(Keys.weightLog('user-1')), hasLength(2));
    expect(store.getJson(Keys.bodyInfo), isNull);
  });

  testWidgets('식사 시간: 설정에서 30분씩 옮기면 식단표에도 보여요', (tester) async {
    final (_, store) = await pumpApp(tester);
    expect(find.text('12:00'), findsNothing);
    await tester.tap(find.text('설정').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('식사 시간'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('식사 시간'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('아침 30분 늦게'));
    await tester.pumpAndSettle();
    expect(find.text('9:00'), findsOneWidget);
    await tester.tap(find.text('다 정했어요'));
    await tester.pumpAndSettle();
    expect(store.getJson(Keys.mealTimes), {'아침': '9:00'});
    expect(find.text('9:00 · 12:30 · 19:00'), findsOneWidget);
    await tester.tap(find.text('식단표'));
    await tester.pumpAndSettle();
    expect(find.text('9:00'), findsOneWidget);
  });
}
