import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/models.dart';
import '../../core/time/clock.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/widgets.dart';
import '../plans/saved_plans_screen.dart';
import 'plan_state.dart';

/// 5. 일주일 식단표: 날짜 탭, 끼니 카드, 하루 합계와 목표 비교
class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(currentPlanProvider);
    return switch (current) {
      AsyncData(value: final v?) => _PlanTabs(view: v),
      AsyncData() => const _EmptyPlan(),
      AsyncError(:final error) => Scaffold(
        appBar: AppBar(title: const Text('식단표')),
        body: ErrorView(
          error: error,
          onRetry: () => ref.invalidate(currentPlanProvider),
        ),
      ),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }
}

class _EmptyPlan extends StatelessWidget {
  const _EmptyPlan();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('식단표')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Mascot(mood: MascotMood.cheer, size: 140),
              const SizedBox(height: 16),
              Text('아직 식단이 없어요', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              const Text(
                '목표에 맞춘 일주일 식단을 만들어 볼까요?',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => context.push('/create'),
                child: const Text('첫 식단 만들기'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanTabs extends ConsumerWidget {
  const _PlanTabs({required this.view});

  final PlanView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = view.plan;
    final first = plan.days.first.date;
    final last = plan.days.last.date;
    return DefaultTabController(
      key: ValueKey(plan.id),
      length: plan.days.length,
      initialIndex: initialDayIndex(plan, ref.watch(clockProvider)()),
      child: Scaffold(
        appBar: AppBar(
          title: Text(plan.period == 'month' ? '한 달 식단' : '이번 주 식단'),
          actions: [
            IconButton(
              tooltip: '새 식단 만들기',
              onPressed: view.offline ? null : () => context.push('/create'),
              icon: const Icon(Icons.add_circle_outline),
            ),
            IconButton(
              tooltip: '이 식단 지우기',
              onPressed: view.offline
                  ? null
                  : () => confirmDeletePlan(
                      context,
                      ref,
                      planId: plan.id,
                      startDate: plan.startDate,
                    ),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(76),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    '${mdKo(first)} ~ ${mdKo(last)} · '
                    '${plan.generator == 'llm' ? 'AI 추천' : '기본 추천'}'
                    '${plan.mealPrep == null ? '' : ' · 밀프렙 ${plan.mealPrep!.batchDays}일분'}'
                    '${plan.lunchbox ? ' · 점심 도시락' : ''}'
                    '${plan.easyCooking ? ' · 쉬운 요리' : ''}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    for (final d in plan.days)
                      Tab(
                        height: 52,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(weekdayKo(d.date)),
                            Text(
                              mdKo(d.date),
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: Column(
          children: [
            if (view.offline) const OfflineBanner(),
            Expanded(
              child: TabBarView(
                children: [
                  for (final d in plan.days)
                    RefreshIndicator(
                      onRefresh: () =>
                          ref.read(currentPlanProvider.notifier).reload(),
                      child: DayView(day: d, readOnly: view.offline),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 하루: 합계 카드 + 끼니 카드들
class DayView extends StatelessWidget {
  const DayView({super.key, required this.day, this.readOnly = false});

  final PlanDay day;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '하루 합계',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    _ToleranceBadge(ok: day.withinTolerance),
                  ],
                ),
                const SizedBox(height: 8),
                TargetBars(totals: day.totals, targets: day.targets),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _DayCheer(day: day),
        const SizedBox(height: 12),
        for (final m in day.meals) ...[
          MealCard(meal: m, readOnly: readOnly),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// 든든이 한마디: 하루 합계를 보고 단백질과 목표 범위를 알려줘요.
class _DayCheer extends StatelessWidget {
  const _DayCheer({required this.day});

  final PlanDay day;

  @override
  Widget build(BuildContext context) {
    final left = (day.targets.proteinG - day.totals.proteinG).round();
    final (mood, text) = switch (day) {
      _ when !day.withinTolerance => (
        MascotMood.worried,
        '오늘은 목표에서 조금 벗어났어요. 메뉴를 바꾸면 다시 맞춰 볼게요.',
      ),
      _ when left > 0 => (MascotMood.basic, '단백질이 ${left}g 모자라요. 간식으로 채워 볼까요?'),
      _ => (MascotMood.proud, '단백질 목표까지 든든하게 채웠어요!'),
    };
    return MascotBubble(message: text, mood: mood);
  }
}

class _ToleranceBadge extends StatelessWidget {
  const _ToleranceBadge({required this.ok});

  final bool ok;

  @override
  Widget build(BuildContext context) {
    final color = ok ? const Color(0xFF2E7D5B) : const Color(0xFFC26A1B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        ok ? '목표 범위 안' : '목표와 차이 있음',
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.meal, this.readOnly = false});

  final Meal meal;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final skipped = meal.state == 'skipped';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: readOnly ? null : () => context.push('/meal/${meal.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    meal.label,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 8),
                  if (meal.state != 'planned') MealStateChip(state: meal.state),
                  const Spacer(),
                  Text(
                    '${fmt(meal.totals.kcal)}kcal',
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (skipped)
                const Text('안 먹은 끼니예요', style: TextStyle(color: Colors.grey))
              else
                for (final i in meal.items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Expanded(child: Text(i.name)),
                        if (i.grams != null || i.isCustom)
                          Text(
                            i.grams != null ? '${fmt(i.grams!)}g' : '직접 입력',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
              const SizedBox(height: 6),
              MacroLine(meal.totals),
            ],
          ),
        ),
      ),
    );
  }
}

class MealStateChip extends StatelessWidget {
  const MealStateChip({super.key, required this.state});

  final String state;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (state) {
      'eaten' => (Icons.check_circle, const Color(0xFF2E7D5B)),
      'locked' => (Icons.lock, const Color(0xFF4A6FA5)),
      'skipped' => (Icons.remove_circle_outline, Colors.grey),
      _ => (Icons.schedule, Colors.grey),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 2),
        Text(
          mealStateNames[state] ?? state,
          style: TextStyle(fontSize: 12, color: color),
        ),
      ],
    );
  }
}
