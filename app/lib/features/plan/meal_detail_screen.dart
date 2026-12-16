import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/theme.dart';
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
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: Text('${mdKo(day.date)} (${weekdayKo(day.date)})'),
        actions: [
          IconButton(
            tooltip: meal.state == 'locked' ? '고정 풀기' : '메뉴 고정',
            onPressed: _busy
                ? null
                : () => _setState(
                    view,
                    meal,
                    meal.state == 'locked' ? 'planned' : 'locked',
                  ),
            icon: Icon(
              meal.state == 'locked' ? Icons.lock : Icons.lock_open,
              color: meal.state == 'locked' ? AppColors.primary : null,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      meal.label,
                      style: TossTextStyle.t3(
                        color: AppColors.title,
                        weight: TossFontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    MealStateChip(state: meal.state),
                  ],
                ),
                const SizedBox(height: 8),
                MacroLine(
                  meal.totals,
                  style: TossTextStyle.st10(color: AppColors.sub),
                ),
              ],
            ),
          ),
          if (meal.state == 'skipped')
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: NoticeBox(
                '안 먹은 끼니라 아래 메뉴는 하루 합계에서 빠져요.',
                icon: Icons.info_outline,
              ),
            ),
          SectionCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                for (final (i, item) in meal.items.indexed) ...[
                  if (i > 0) const Divider(indent: 20, endIndent: 20),
                  Opacity(
                    opacity: meal.state == 'skipped' ? 0.45 : 1,
                    child: _ItemCard(
                      item: item,
                      canSwap: editable && !item.isCustom && !_busy,
                      onSwap: () => _openSwap(view, meal, item),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SectionCard(
            title: '이날 합계',
            child: TargetBars(totals: day.totals, targets: day.targets),
          ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
              ],
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy || meal.state == 'eaten'
                  ? null
                  : () => _setState(view, meal, 'eaten'),
              child: const Text('계획대로 먹었어요'),
            ),
          ],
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
    return InkWell(
      onTap: item.dishId == null
          ? null
          : () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => DishSheet(dishId: item.dishId!),
            ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: Text(
                          item.name,
                          style: TossTextStyle.t5(
                            color: AppColors.title,
                            weight: TossFontWeight.semiBold,
                          ),
                        ),
                      ),
                      if (item.isCustom || item.grams != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          item.isCustom ? '직접 입력' : '${fmt(item.grams!)}g',
                          style: TossTextStyle.st11(color: AppColors.hint),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  MacroLine(item.nutrition),
                ],
              ),
            ),
            if (canSwap)
              TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.primaryWeak,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: TossTextStyle.st11(
                    weight: TossFontWeight.semiBold,
                  ),
                ),
                onPressed: onSwap,
                child: const Text('바꾸기'),
              ),
          ],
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
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d.dish.name,
                style: TossTextStyle.t3(
                  color: AppColors.title,
                  weight: TossFontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${slotRoleNames[d.dish.slotRole] ?? ''} · '
                '${cuisineNames[d.dish.cuisine] ?? ''} · 1인분',
                style: TossTextStyle.st11(color: AppColors.sub),
              ),
              const SizedBox(height: 12),
              MacroLine(d.dish.perServing),
              if (d.allergens.isNotEmpty) ...[
                const SizedBox(height: 12),
                NoticeBox(
                  '알레르기 성분: '
                  '${[for (final a in d.allergens) allergenNames[a] ?? a].join(', ')}',
                  tone: NoticeTone.warning,
                  icon: Icons.warning_amber_rounded,
                ),
              ],
              const SizedBox(height: 24),
              Text(
                '재료 (기본 레시피 기준)',
                style: TossTextStyle.st11(
                  color: AppColors.hint,
                  weight: TossFontWeight.semiBold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                style: TossTextStyle.t6(color: AppColors.body),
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
