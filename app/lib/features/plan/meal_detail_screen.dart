import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/widgets.dart';
import 'plan_screen.dart';
import 'plan_state.dart';
import 'swap_sheet.dart';

/// 6. 한 끼 상세: 메뉴별 양(g)과 탄단지. 레시피 단계는 보여주지 않아요(2026-12-14 결정).
class MealDetailScreen extends ConsumerStatefulWidget {
  const MealDetailScreen({super.key, required this.mealId});

  final int mealId;

  @override
  ConsumerState<MealDetailScreen> createState() => _MealDetailScreenState();
}

class _MealDetailScreenState extends ConsumerState<MealDetailScreen> {
  bool _busy = false;

  Future<void> _setState(PlanView view, Meal meal, String state) async {
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(repositoryProvider)
          .updateMeal(view.plan.id, meal.id, state: state);
      ref.read(currentPlanProvider.notifier).replaceDay(r.day);
      if (!mounted) return;
      final carry = r.carryOver;
      if (carry == null) {
        showSnack(context, _doneText(state));
      } else {
        // 다음 날로 넘긴 내용은 놓치지 않게 대화상자로 보여줘요.
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('남은 끼니를 다시 맞췄어요'),
            content: Text(carry.message),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('확인'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _doneText(String state) => switch (state) {
    'eaten' => '먹은 걸로 기록하고 남은 끼니 양을 다시 맞췄어요.',
    'skipped' => '안 먹은 걸로 기록하고 남은 끼니 양을 다시 맞췄어요.',
    'locked' => '이 끼니 메뉴를 고정했어요. 양만 바뀔 수 있어요.',
    _ => '계획 상태로 되돌렸어요.',
  };

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(currentPlanProvider).value;
    final meal = view?.meal(widget.mealId);
    final day = view?.dayOfMeal(widget.mealId);
    if (view == null || meal == null || day == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('끼니를 찾을 수 없어요')),
      );
    }
    final editable = meal.state == 'planned' || meal.state == 'locked';
    return Scaffold(
      appBar: AppBar(
        title: Text('${mdKo(day.date)} (${weekdayKo(day.date)}) ${meal.label}'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              MealStateChip(state: meal.state),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: MacroLine(meal.totals),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (meal.state == 'skipped')
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                '안 먹은 끼니라 아래 메뉴는 하루 합계에서 빠져요.',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          for (final item in meal.items) ...[
            Opacity(
              opacity: meal.state == 'skipped' ? 0.45 : 1,
              child: _ItemCard(
                item: item,
                canSwap: editable && !item.isCustom && !_busy,
                onSwap: () => _openSwap(view, meal, item),
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('이날 합계', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  TargetBars(totals: day.totals, targets: day.targets),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy || meal.state == 'eaten'
                          ? null
                          : () => _setState(view, meal, 'eaten'),
                      icon: const Icon(Icons.check),
                      label: const Text('계획대로 먹었어요'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => context.push('/meal/${meal.id}/edit'),
                      child: const Text('다르게 먹었어요'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy || meal.state == 'skipped'
                          ? null
                          : () => _setState(view, meal, 'skipped'),
                      child: const Text('안 먹었어요'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: meal.state == 'locked' ? '고정 풀기' : '메뉴 고정',
                    onPressed: _busy
                        ? null
                        : () => _setState(
                            view,
                            meal,
                            meal.state == 'locked' ? 'planned' : 'locked',
                          ),
                    icon: Icon(
                      meal.state == 'locked' ? Icons.lock_open : Icons.lock,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openSwap(PlanView view, Meal meal, PlanItem item) async {
    // 바꾸기 횟수를 다 쓰면 시트가 안내 문구를 돌려줘요.
    final upgrade = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SwapSheet(planId: view.plan.id, meal: meal, item: item),
    );
    if (upgrade != null && mounted) {
      await askUpgrade(context, upgrade, action: '무제한 바꾸기 알아보기');
    }
  }
}

class _ItemCard extends ConsumerWidget {
  const _ItemCard({
    required this.item,
    required this.canSwap,
    required this.onSwap,
  });

  final PlanItem item;
  final bool canSwap;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: item.dishId == null
            ? null
            : () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                builder: (_) => DishSheet(dishId: item.dishId!),
              ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.isCustom
                          ? '직접 입력'
                          : '${item.grams != null ? '${fmt(item.grams!)}g · ' : ''}'
                                '${item.portion}인분',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    MacroLine(item.nutrition),
                  ],
                ),
              ),
              if (canSwap)
                TextButton.icon(
                  onPressed: onSwap,
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: const Text('바꾸기'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 메뉴 정보: 1인분 탄단지, 알레르기, 들어가는 재료 (레시피 단계는 없음)
class DishSheet extends ConsumerWidget {
  const DishSheet({super.key, required this.dishId});

  final int dishId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<DishDetail>(
      future: ref.read(repositoryProvider).dish(dishId),
      builder: (context, snap) {
        if (snap.hasError) {
          return SizedBox(height: 200, child: ErrorView(error: snap.error!));
        }
        final d = snap.data;
        if (d == null) {
          return const SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(d.dish.name, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                '${slotRoleNames[d.dish.slotRole] ?? ''} · '
                '${cuisineNames[d.dish.cuisine] ?? ''}'
                '${d.dish.servingG != null ? ' · 1인분 ${fmt(d.dish.servingG!)}g' : ''}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              MacroLine(d.dish.perServing),
              if (d.allergens.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final a in d.allergens)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.warning_amber, size: 16),
                        label: Text(allergenNames[a] ?? a),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Text('재료 (1인분)', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                [
                  for (final i in d.ingredients)
                    '${i.name} ${fmt(i.grams)}g${i.eaten ? '' : '(국물용)'}',
                ].join(', '),
              ),
            ],
          ),
        );
      },
    );
  }
}
