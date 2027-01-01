import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/time/clock.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/widgets.dart';
import 'plan_state.dart';
import 'recent_meals.dart';

String mealDoneText(String state) => switch (state) {
  'eaten' => '먹은 걸로 기록했어요.',
  'skipped' => '안 먹은 걸로 기록했어요.',
  'log' => '기록을 지웠어요. 먹은 메뉴를 다시 고를 수 있어요.',
  'locked' => '메뉴를 고정했어요. 다른 끼니를 고쳐도 이 메뉴는 그대로고 양만 맞춰요.',
  _ => '계획 상태로 되돌렸어요.',
};

/// 짜 준 끼니를 안 먹었다고 적으면 식단이 바뀌는 첫날. 바뀌지 않으면 null.
/// 먹고 기록 끼니이거나, 이 식단에 다시 짤 날이 남지 않았으면 바뀌지 않아요 (서버와 같은 규칙).
DateTime? replanDate(PlanView view, Meal meal, DateTime now) {
  final day = view.dayOfMeal(meal.id);
  final planned = meal.state == 'planned' || meal.state == 'locked';
  if (day == null || !planned || meal.items.isEmpty) return null;
  final today = DateTime(now.year, now.month, now.day);
  final from = day.date.isAfter(today) ? day.date : today;
  DateTime? first;
  for (final d in view.plan.days) {
    if (d.planId == day.planId && d.date.isAfter(from)) {
      if (first == null || d.date.isBefore(first)) first = d.date;
    }
  }
  return first;
}

/// "안 먹었어요"를 저장하기 전에 불러요. 앞으로의 식단이 바뀌면 먼저 물어보고, 안 바뀌면 바로 true예요.
Future<bool> confirmSkip(BuildContext context, WidgetRef ref, Meal meal) async {
  final view = ref.read(currentPlanProvider).value;
  final now = ref.read(clockProvider)();
  final from = view == null ? null : replanDate(view, meal, now);
  if (from == null) return true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('${meal.label}은 안 먹은 걸로 할까요?'),
      content: Text(
        wrapByWords(
          '남은 재료를 먼저 쓰도록 ${mdKo(from)}부터 식단을 다시 만들어요. '
          '다시 만든 식단은 되돌릴 수 없어요.',
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: dialogActions(
        context: ctx,
        cancel: '취소',
        confirm: '안 먹었어요',
        onConfirm: () => Navigator.pop(ctx, true),
      ),
    ),
  );
  return ok ?? false;
}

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
      // 먹고 기록 끼니의 기록을 취소하면 서버가 빈칸(log)으로 되돌려요
      final now = r.day.meals.where((m) => m.id == meal.id).firstOrNull;
      showSnack(context, mealDoneText(now?.state ?? state));
    }
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

/// 식단에 없는 음식의 끼니 이름 (최근 먹은 것을 간식끼리 보여 줘요)
const extraFoodLabel = '간식';

/// 식단에 없는 음식을 그날 먹은 것에 더해요. 더한 음식들을 돌려주고, 못 더했으면 알리고 null.
Future<List<ExtraFood>?> addExtraFoods(
  BuildContext context,
  WidgetRef ref, {
  required PlanDay day,
  required List<MealItemInput> items,
  String label = extraFoodLabel,
}) async {
  try {
    final plan = ref.read(currentPlanProvider).value?.plan;
    final planId = day.planId ?? plan!.id;
    final before = {
      for (final d in plan?.days ?? const <PlanDay>[])
        for (final e in d.extras) e.id,
    };
    final now = await ref
        .read(repositoryProvider)
        .addExtras(planId, day.date, items, label: label);
    ref.read(currentPlanProvider.notifier).replaceDay(now);
    ref.invalidate(recentMealsProvider);
    if (context.mounted) showSnack(context, '하루 합계에 더했어요.');
    return [
      for (final e in now.extras)
        if (!before.contains(e.id)) e,
    ];
  } catch (e) {
    if (context.mounted) showError(context, e);
    return null;
  }
}

/// 하루 합계에서 음식 하나를 빼요. 잘못 눌렀으면 되돌릴 수 있어요.
Future<void> removeExtraFood(
  BuildContext context,
  WidgetRef ref, {
  required PlanDay day,
  required ExtraFood food,
}) async {
  final repo = ref.read(repositoryProvider);
  final plans = ref.read(currentPlanProvider.notifier);
  try {
    final planId = day.planId ?? ref.read(currentPlanProvider).value!.plan.id;
    plans.replaceDay(await repo.removeExtra(planId, food.id));
    if (!context.mounted) return;
    ref.invalidate(recentMealsProvider);
    showSnack(
      context,
      '${food.name} 기록을 뺐어요.',
      actionLabel: '되돌리기',
      // 다른 날로 넘어간 뒤에 눌러도 되게 화면(ref)을 쓰지 않아요
      onAction: () async {
        try {
          plans.replaceDay(
            await repo.addExtras(planId, day.date, [
              food.toInput(),
            ], label: food.label),
          );
        } catch (_) {
          // 되돌리기 실패는 다시 더할 수 있어요
        }
      },
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// 짜 준 끼니를 안 먹어서 내일부터 다시 짠 경우의 안내. 다시 안 짰으면 null.
String? replanText(MealUpdateResult r) {
  if (r.replannedFrom == null) return null;
  if (r.lunchboxGone) {
    return '오늘 저녁을 안 만들어서 내일 도시락으로 쌀 몫이 없어요. '
        '내일 점심은 남은 재료로 다시 만들었어요. 사 먹을 거면 내일 점심을 "먹고 기록"으로 적어 주세요.';
  }
  return '기록했어요. 남은 재료를 먼저 쓰게 내일부터 식단을 다시 만들었어요.';
}
