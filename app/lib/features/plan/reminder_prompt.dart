import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/notify/meal_reminders.dart';
import '../../core/storage/local_store.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'plan_state.dart';

/// 끼니 기록 알림을 켜거나 꺼요. 켜졌으면 true.
Future<bool> setMealReminders(
  BuildContext context,
  WidgetRef ref,
  bool on,
) async {
  final store = ref.read(localStoreProvider);
  final reminders = ref.read(mealRemindersProvider);
  if (!on) {
    await reminders.disable();
    await store.setBool(Keys.mealReminders, false);
    return false;
  }
  final ok = await reminders.enable();
  await store.setBool(Keys.mealReminders, ok);
  final plan = ref.read(currentPlanProvider).value?.plan;
  if (ok && plan != null && plan.isReady) await reminders.sync(plan);
  if (context.mounted) {
    showSnack(
      context,
      ok
          ? '끼니 뒤에 알림을 보내 드려요. 알림 버튼으로 바로 기록할 수 있어요.'
          : '알림이 꺼져 있어요. 휴대폰 설정에서 잇츠플랜 알림을 허용해 주세요.',
    );
  }
  return ok;
}

/// 식단표 위에 한 번만 보여 주는 "기록 알림 받을까요?" 안내
class ReminderPrompt extends ConsumerStatefulWidget {
  const ReminderPrompt({super.key});

  @override
  ConsumerState<ReminderPrompt> createState() => _ReminderPromptState();
}

class _ReminderPromptState extends ConsumerState<ReminderPrompt> {
  bool _hidden = false;

  Future<void> _close() async {
    await ref.read(localStoreProvider).setBool(Keys.reminderAsked, true);
    if (mounted) setState(() => _hidden = true);
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(localStoreProvider);
    if (_hidden ||
        store.getBool(Keys.reminderAsked) ||
        store.getBool(Keys.mealReminders)) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.primaryWeak,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.notifications_none, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '끼니 뒤에 기록 알림을 받을까요?\n기록하면 남은 끼니 양을 맞춰 드려요.',
              style: TossTextStyle.st11(color: AppColors.body),
            ),
          ),
          TextButton(
            onPressed: () async {
              await setMealReminders(context, ref, true);
              await _close();
            },
            child: const Text('받기'),
          ),
          IconButton(
            tooltip: '닫기',
            onPressed: _close,
            icon: const Icon(Icons.close, size: 18, color: TossColors.grey500),
          ),
        ],
      ),
    );
  }
}
