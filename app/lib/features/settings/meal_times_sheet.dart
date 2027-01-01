import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/notify/meal_reminders.dart';
import '../../core/notify/meal_times.dart';
import '../../core/storage/local_store.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../plan/plan_state.dart';

/// 식사 시간 정하기: 아침·점심·저녁을 보통 몇 시에 먹는지. 기록 알림이 여기에 맞춰 와요.
Future<void> showMealTimes(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const _MealTimesSheet(),
);

class _MealTimesSheet extends ConsumerWidget {
  const _MealTimesSheet();

  /// 30분씩 당기거나 미뤄요
  Future<void> _move(WidgetRef ref, String label, int minutes) async {
    final times = ref.read(mealTimesProvider);
    final t = times.of(label)!;
    final at = (t.$1 * 60 + t.$2 + minutes) % (24 * 60);
    final store = ref.read(localStoreProvider);
    await times.save(store, label, (at ~/ 60, at % 60));
    ref.invalidate(mealTimesProvider);
    // 알림을 켜 뒀으면 새 시각으로 다시 예약해요
    final plan = ref.read(currentPlanProvider).value?.plan;
    if (store.getBool(Keys.mealReminders) && plan != null && plan.isReady) {
      unawaited(ref.read(mealRemindersProvider).sync(plan).catchError((_) {}));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final times = ref.watch(mealTimesProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '보통 몇 시에 드세요?',
              style: TossTextStyle.t4(
                color: AppColors.title,
                weight: TossFontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              wrapByWords('기록 알림을 켜면 밥 먹고 한 시간 뒤에 알려 드려요.'),
              style: TossTextStyle.st11(color: AppColors.sub),
            ),
            const SizedBox(height: 12),
            for (final l in MealTimes.labels)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l,
                        style: TossTextStyle.t6(
                          color: AppColors.title,
                          weight: TossFontWeight.medium,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '$l 30분 일찍',
                      onPressed: () => _move(ref, l, -30),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 64),
                      child: Text(
                        clockText(times.of(l)!),
                        textAlign: TextAlign.center,
                        style: TossTextStyle.t5(
                          color: AppColors.title,
                          weight: TossFontWeight.semiBold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '$l 30분 늦게',
                      onPressed: () => _move(ref, l, 30),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('다 정했어요'),
            ),
          ],
        ),
      ),
    );
  }
}
