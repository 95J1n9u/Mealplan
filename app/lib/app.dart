import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/api/api_client.dart';
import 'core/auth/session.dart';
import 'core/notify/meal_reminders.dart';
import 'core/router/app_router.dart';
import 'core/storage/local_store.dart';
import 'core/ui/theme.dart';
import 'features/plan/meal_photos.dart';
import 'features/plan/plan_state.dart';
import 'features/settings/settings_screen.dart' show entitlementsProvider;

class MealPlanApp extends ConsumerStatefulWidget {
  const MealPlanApp({super.key});

  @override
  ConsumerState<MealPlanApp> createState() => _MealPlanAppState();
}

class _MealPlanAppState extends ConsumerState<MealPlanApp>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _routes;
  StreamSubscription<void>? _planGone;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 알림을 눌러 앱을 열면 그 끼니 화면으로 가요.
    _routes = reminderRoutes.stream.listen(
      (r) => ref.read(routerProvider).push(r),
    );
    // 서버에 없는 식단을 보고 있으면 (계정이 바뀌었거나 지운 식단) 버리고 다시 받아요.
    _planGone = planGoneEvents.stream.listen(
      (_) => ref.read(currentPlanProvider.notifier).forget(),
    );
    unawaited(_flush());
  }

  @override
  void dispose() {
    _planGone?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _routes?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_flush());
  }

  /// 알림 버튼으로 남긴 기록을 보내고, 보낸 게 있으면 식단을 다시 받아요.
  Future<void> _flush() async {
    try {
      if (await ref.read(mealRemindersProvider).flush()) {
        await ref.read(currentPlanProvider.notifier).reload();
      }
    } catch (_) {
      // 못 보낸 기록은 다음에 다시 보내요.
    }
  }

  @override
  Widget build(BuildContext context) {
    // 식단이 바뀌면 (기록·다시 짜기) 알림을 다시 예약해요. 기록한 끼니는 알림이 없어요.
    // 로그아웃·탈퇴·초기화 뒤에는 앞 계정의 식단을 메모리에서도 버려요.
    ref.listen(sessionProvider, (prev, next) {
      if (next == SessionPhase.loggedOut || prev == SessionPhase.loggedOut) {
        ref.invalidate(currentPlanProvider);
        ref.invalidate(entitlementsProvider);
        // 모은 사진은 계정마다 따로 있어요
        ref.invalidate(mealDiaryProvider);
      }
    });
    ref.listen(currentPlanProvider, (_, next) {
      final plan = next.value?.plan;
      if (plan == null || !plan.isReady) return;
      if (!ref.read(localStoreProvider).getBool(Keys.mealReminders)) return;
      unawaited(ref.read(mealRemindersProvider).sync(plan).catchError((_) {}));
    });
    return MaterialApp.router(
      title: '잇츠플랜',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
