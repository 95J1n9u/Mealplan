import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/models/models.dart';
import '../../core/time/clock.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/theme.dart';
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
      body: EmptyState(
        art: const Mascot(mood: MascotMood.cheer, size: 150),
        title: '아직 식단이 없어요',
        description: '목표에 맞춘 일주일 식단을 만들어 볼까요?',
        action: FilledButton(
          onPressed: () => context.push('/create'),
          child: const Text('첫 식단 만들기'),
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
    final tags = [
      plan.generator == 'llm' ? 'AI 추천' : '기본 추천',
      if (plan.mealPrep != null) '밀프렙 ${plan.mealPrep!.batchDays}일분',
      if (plan.lunchbox) '점심 도시락',
      if (plan.easyCooking) '쉬운 요리',
    ];
    return DefaultTabController(
      key: ValueKey(plan.id),
      length: plan.days.length,
      initialIndex: initialDayIndex(plan, ref.watch(clockProvider)()),
      child: Scaffold(
        backgroundColor: AppColors.page,
        appBar: AppBar(
          title: Text(
            plan.period == 'week' ? '이번 주 식단' : '${periodKo(plan.period)} 식단',
          ),
          actions: [
            IconButton(
              tooltip: '새 식단 만들기',
              onPressed: view.offline ? null : () => context.push('/create'),
              icon: const Icon(Icons.add),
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
            const SizedBox(width: 8),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text(
                    '${mdKo(first)} ~ ${mdKo(last)} · ${tags.join(' · ')}',
                    style: TossTextStyle.st11(color: AppColors.sub),
                  ),
                ),
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: AppColors.title,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: TossColors.grey600,
                  splashBorderRadius: BorderRadius.circular(14),
                  tabs: [
                    for (final d in plan.days)
                      Tab(
                        height: 56,
                        child: SizedBox(
                          width: 40,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                weekdayKo(d.date),
                                style: TossTextStyle.st12(
                                  weight: TossFontWeight.medium,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${d.date.day}',
                                style: TossTextStyle.t6(
                                  weight: TossFontWeight.bold,
                                ),
                              ),
                            ],
                          ),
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
      padding: const EdgeInsets.only(top: 12, bottom: 24),
      children: [
        SectionCard(
          title: '하루 합계',
          trailing: _ToleranceBadge(ok: day.withinTolerance),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TargetBars(
                totals: day.totals,
                targets: day.targets,
                eaten: eatenTotals(day),
              ),
              if (eatenTotals(day) != null) ...[
                const SizedBox(height: 4),
                Text(
                  '진한 색은 먹은 양, 연한 색은 남은 계획이에요',
                  style: TossTextStyle.st13(color: AppColors.hint),
                ),
              ],
              const SizedBox(height: 14),
              _DayCheer(day: day),
            ],
          ),
        ),
        for (final m in day.meals) MealCard(meal: m, readOnly: readOnly),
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
    return NoticeBox(text, leading: Mascot(mood: mood, size: 40));
  }
}

class _ToleranceBadge extends StatelessWidget {
  const _ToleranceBadge({required this.ok});

  final bool ok;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = ok
        ? (TossColors.blue600, AppColors.primaryWeak)
        : (TossColors.orange700, TossColors.orange50);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        ok ? '목표 범위 안' : '목표와 차이 있음',
        style: TossTextStyle.st12(color: fg, weight: TossFontWeight.semiBold),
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
    final skipped = meal.state == 'skipped';
    return SectionCard(
      onTap: readOnly ? null : () => context.push('/meal/${meal.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                meal.label,
                style: TossTextStyle.t5(
                  color: AppColors.title,
                  weight: TossFontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              if (meal.state != 'planned') MealStateChip(state: meal.state),
              const Spacer(),
              Text(
                '${fmt(meal.totals.kcal)}kcal',
                style: TossTextStyle.t6(
                  color: AppColors.body,
                  weight: TossFontWeight.semiBold,
                ),
              ),
              if (!readOnly)
                const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: TossColors.grey400,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (skipped)
            Text('안 먹은 끼니예요', style: TossTextStyle.t6(color: AppColors.hint))
          else
            for (final i in meal.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        i.name,
                        style: TossTextStyle.t6(color: AppColors.body),
                      ),
                    ),
                    if (i.grams != null || i.isCustom)
                      Text(
                        i.grams != null ? '${fmt(i.grams!)}g' : '직접 입력',
                        style: TossTextStyle.st11(color: AppColors.hint),
                      ),
                  ],
                ),
              ),
          const SizedBox(height: 12),
          MacroLine(meal.totals),
        ],
      ),
    );
  }
}

class MealStateChip extends StatelessWidget {
  const MealStateChip({super.key, required this.state});

  final String state;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (state) {
      'eaten' => (TossColors.green600, TossColors.green50),
      'locked' => (TossColors.blue600, AppColors.primaryWeak),
      _ => (TossColors.grey600, AppColors.fill),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        mealStateNames[state] ?? state,
        style: TossTextStyle.st12(color: fg, weight: TossFontWeight.semiBold),
      ),
    );
  }
}
