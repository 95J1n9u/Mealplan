import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/notify/meal_reminders.dart';
import 'core/router/app_router.dart';
import 'core/storage/local_store.dart';
import 'core/ui/theme.dart';
import 'features/plan/plan_state.dart';

class MealPlanApp extends ConsumerStatefulWidget {
  const MealPlanApp({super.key});

  @override
  ConsumerState<MealPlanApp> createState() => _MealPlanAppState();
}

class _MealPlanAppState extends ConsumerState<MealPlanApp>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _routes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 알림을 눌러 앱을 열면 그 끼니 화면으로 가요.
    _routes = reminderRoutes.stream.listen(
      (r) => ref.read(routerProvider).push(r),
    );
    unawaited(_flush());
  }

  @override
  void dispose() {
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
    if (!ref.read(localStoreProvider).getBool(Keys.mealReminders)) return;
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
