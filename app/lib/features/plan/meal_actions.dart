import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/widgets.dart';
import 'plan_state.dart';
import 'recent_meals.dart';

String mealDoneText(String state) => switch (state) {
  'eaten' => '먹은 걸로 기록했어요.',
  'skipped' => '안 먹은 걸로 기록했어요.',
  'locked' => '메뉴를 고정했어요. 다른 끼니를 고쳐도 이 메뉴는 그대로고 양만 맞춰요.',
  _ => '계획 상태로 되돌렸어요.',
};

/// 끼니 상태를 바꿔요 (먹음·안 먹음·고정·계획). 성공하면 true.
///
/// 남은 끼니를 다시 맞춘 내용(다음 날로 넘김 등)이 있으면 대화상자로 보여 줘요.
/// [undo]를 주면 알림에 "되돌리기"가 붙어요 (식단표에서 바로 체크할 때).
/// [items]를 주면 그 메뉴로 바꿔 기록해요 (최근 먹은 것). 되돌리면 메뉴도 함께 돌아가요.
Future<bool> setMealState(
  BuildContext context,
  WidgetRef ref, {
  required String planId,
  required Meal meal,
  required String state,
  bool undo = false,
  List<MealItemInput>? items,
}) async {
  final before = meal.state;
  try {
    final r = await ref
        .read(repositoryProvider)
        .updateMeal(planId, meal.id, state: state, items: items);
    ref.read(currentPlanProvider.notifier).replaceDay(r.day);
    ref.invalidate(recentMealsProvider);
    if (r.replannedFrom != null) {
      // 내일부터 다시 짰으니 식단 전체를 다시 받아요
      await ref.read(currentPlanProvider.notifier).reload();
    }
    if (!context.mounted) return true;
    final replanMessage = replanText(r);
    if (r.lunchboxGone) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('내일 도시락이 없어졌어요'),
          content: Text(replanMessage!),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('확인'),
            ),
          ],
        ),
      );
    } else if (replanMessage != null) {
      showSnack(context, replanMessage);
    } else if (undo) {
      showSnack(
        context,
        '${meal.label} ${mealDoneText(state)}',
        actionLabel: '되돌리기',
        onAction: () async {
          try {
            final r = await ref
                .read(repositoryProvider)
                .updateMeal(
                  planId,
                  meal.id,
                  state: before,
                  items: items == null
                      ? null
                      : [for (final i in meal.items) i.toInput()],
                );
            ref.read(currentPlanProvider.notifier).replaceDay(r.day);
          } catch (_) {
            // 되돌리기 실패는 끼니 상세에서 다시 고칠 수 있어요.
          }
        },
      );
    } else {
      showSnack(context, mealDoneText(state));
    }
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

/// 짜 준 끼니를 안 먹어서 내일부터 다시 짠 경우의 안내. 다시 안 짰으면 null.
String? replanText(MealUpdateResult r) {
  if (r.replannedFrom == null) return null;
  if (r.lunchboxGone) {
    return '오늘 저녁을 안 만들어서 내일 도시락으로 쌀 몫이 없어요. '
        '내일 점심은 남은 재료로 다시 짰어요. 사 먹을 거면 내일 점심을 "먹고 기록"으로 적어 주세요.';
  }
  return '기록했어요. 남은 재료를 먼저 쓰게 내일부터 식단을 다시 짰어요.';
}
