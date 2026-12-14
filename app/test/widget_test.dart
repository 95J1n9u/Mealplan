import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mealplan/app.dart';
import 'package:mealplan/features/health/health_api.dart';

class _FakeHealthApi implements HealthApi {
  _FakeHealthApi(this.result);

  final HealthStatus result;

  @override
  Future<HealthStatus> fetch() async => result;
}

void main() {
  testWidgets('서버가 정상이면 정상 문구를 보여줌', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          healthApiProvider.overrideWithValue(
            _FakeHealthApi(
              const HealthStatus(httpStatus: 200, status: 'ok', db: 'ok'),
            ),
          ),
        ],
        child: const MealPlanApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('서버 연결 정상'), findsOneWidget);
    expect(find.text('HTTP 200 · status: ok · db: ok'), findsOneWidget);
  });

  testWidgets('DB가 안 붙으면 경고 문구를 보여줌', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          healthApiProvider.overrideWithValue(
            _FakeHealthApi(
              const HealthStatus(
                httpStatus: 503,
                status: 'degraded',
                db: 'unavailable',
              ),
            ),
          ),
        ],
        child: const MealPlanApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('서버는 켜졌지만 DB 연결 안 됨'), findsOneWidget);
  });
}
