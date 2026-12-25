import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/core/models/models.dart';
import 'package:mealplan/core/ui/text_wrap.dart';
import 'package:mealplan/features/report/weekly_report_screen.dart';

Future<void> pumpReport(WidgetTester tester, WeeklyReport report) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [weeklyReportProvider.overrideWith((ref) async => report)],
      child: const MaterialApp(home: WeeklyReportScreen()),
    ),
  );
  await tester.pump();
  await tester.pump();
}

WeeklyReport report({required int days, required int recorded}) => WeeklyReport(
  days: days,
  recordedDays: recorded == 0 ? 0 : days,
  proteinDays: days,
  avgKcal: 2587,
  avgProtein: 134,
  targetKcal: 2640,
  targetProtein: 118,
  skippedMeals: 0,
  tips: const ['아직 기록이 없어요.'],
  recordedMeals: recorded,
  totalMeals: days * 3,
);

void main() {
  testWidgets('주간 리포트: 기록이 없으면 짜 준 대로 셈했다고 알려요', (tester) async {
    await pumpReport(tester, report(days: 2, recorded: 0));
    expect(find.text('0/6끼'), findsOneWidget);
    expect(
      find.text(wrapByWords('기록한 끼니가 없어서 짜 준 대로 먹었다고 보고 셈했어요.')),
      findsOneWidget,
    );
  });

  testWidgets('주간 리포트: 지난 날이 없으면 빈 화면을 보여요', (tester) async {
    await pumpReport(tester, report(days: 0, recorded: 0));
    expect(find.text('아직 리포트가 없어요'), findsOneWidget);
    expect(find.text('코치 한마디'), findsNothing);
  });
}
