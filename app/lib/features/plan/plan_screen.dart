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
import 'meal_actions.dart';
import 'plan_state.dart';
import 'reminder_prompt.dart';
import 'today_cards.dart';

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
      _ => const Scaffold(body: WakingLoader(art: MascotHop(size: 110))),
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
          title: Text('${periodKo(plan.period)} 식단'),
          actions: [
            IconButton(
              tooltip: '새 식단 만들기',
              onPressed: view.offline ? null : () => context.push('/create'),
              icon: const Icon(Icons.add),
            ),
            // 지우기처럼 되돌릴 수 없는 일은 바로 누르지 않게 메뉴 안에 둬요.
            PopupMenuButton<String>(
              tooltip: '더 보기',
              enabled: !view.offline,
              icon: const Icon(Icons.more_vert),
              onSelected: (v) => switch (v) {
                'saved' => context.go('/history'),
                _ => confirmDeletePlan(
                  context,
                  ref,
                  planId: plan.id,
                  startDate: plan.startDate,
                ),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'saved', child: Text('저장한 식단 보기')),
                PopupMenuItem(value: 'delete', child: Text('이 식단 지우기')),
              ],
            ),
            const SizedBox(width: 4),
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
            // 저장한 식단을 먼저 보여 주는 동안 새로 받는 중이라는 표시
            if (view.syncing)
              const LinearProgressIndicator(minHeight: 2)
            else
              const SizedBox(height: 2),
            if (!view.offline && planEnding(plan, ref.watch(clockProvider)()))
              PlanEndCard(plan: plan)
            else if (!view.offline)
              const ReminderPrompt(),
            Expanded(
              child: TabBarView(
                children: [
                  for (final d in plan.days)
                    RefreshIndicator(
                      onRefresh: () =>
                          ref.read(currentPlanProvider.notifier).reload(),
                      child: DayView(
                        day: d,
                        planId: plan.id,
                        readOnly: view.offline,
                      ),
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

/// 하루: 접히는 합계 요약 + 끼니 카드들 (메뉴가 첫 화면에 보이게 합계는 접어 둬요)
class DayView extends ConsumerWidget {
  const DayView({
    super.key,
    required this.day,
    this.planId,
    this.readOnly = false,
  });

  final PlanDay day;
  final String? planId;
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final today =
        day.date.year == now.year &&
        day.date.month == now.month &&
        day.date.day == now.day;
    return ListView(
      padding: const EdgeInsets.only(top: 12, bottom: 24),
      children: [
        if (today && planId != null && !readOnly)
          TodayCard(day: day, planId: planId!),
        DaySummary(day: day),
        for (final m in day.meals)
          MealCard(meal: m, day: day, planId: planId, readOnly: readOnly),
      ],
    );
  }
}

/// 하루 합계 한 줄: 열량 막대와 탄단지 숫자, 기록한 끼니 수. 누르면 자세히 펼쳐요.
class DaySummary extends StatefulWidget {
  const DaySummary({super.key, required this.day});

  final PlanDay day;

  @override
  State<DaySummary> createState() => _DaySummaryState();
}

class _DaySummaryState extends State<DaySummary> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final day = widget.day;
    final eaten = eatenTotals(day);
    final done = day.meals.where(
      (m) => m.state != 'planned' && m.state != 'locked',
    );
    final t = day.totals;
    final g = day.targets;
    final ratio = g.kcal <= 0 ? 0.0 : (t.kcal / g.kcal).clamp(0.0, 1.0);
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
      onTap: () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: fmt(t.kcal),
                            style: TossTextStyle.t5(
                              color: AppColors.title,
                              weight: TossFontWeight.bold,
                            ),
                          ),
                          TextSpan(
                            text: ' / ${fmt(g.kcal)}kcal',
                            style: TossTextStyle.st11(color: AppColors.hint),
                          ),
                        ],
                      ),
                    ),
                    _ToleranceBadge(ok: day.withinTolerance),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${done.length}/${day.meals.length}끼 기록',
                style: TossTextStyle.st11(color: AppColors.sub),
              ),
              Icon(
                _open ? Icons.expand_less : Icons.expand_more,
                color: TossColors.grey400,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: AppColors.fill,
              color: AppColors.title,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '탄 ${fmt(t.carbG)}/${fmt(g.carbG)}g · '
            '단 ${fmt(t.proteinG)}/${fmt(g.proteinG)}g · '
            '지 ${fmt(t.fatG)}/${fmt(g.fatG)}g',
            style: TossTextStyle.st11(color: AppColors.sub),
          ),
          AnimatedSize(
            duration: TossDuration.fast,
            alignment: Alignment.topCenter,
            child: !_open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TargetBars(totals: t, targets: g, eaten: eaten),
                        if (eaten != null) ...[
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
          ),
        ],
      ),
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

/// 끼니 카드. 오늘·지난 끼니는 오른쪽 동그라미를 눌러 바로 "먹었어요"로 기록해요.
class MealCard extends ConsumerStatefulWidget {
  const MealCard({
    super.key,
    required this.meal,
    this.day,
    this.planId,
    this.readOnly = false,
  });

  final Meal meal;
  final PlanDay? day;
  final String? planId;
  final bool readOnly;

  @override
  ConsumerState<MealCard> createState() => _MealCardState();
}

class _MealCardState extends ConsumerState<MealCard> {
  bool _busy = false;

  /// 오늘이나 지난 날 끼니만 바로 체크해요 (내일 끼니를 먹었다고 할 일은 없어요).
  bool get _canCheck {
    final day = widget.day;
    if (widget.readOnly || widget.planId == null || day == null) return false;
    final now = ref.read(clockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    return !day.date.isAfter(today);
  }

  Future<void> _toggle() async {
    final meal = widget.meal;
    setState(() => _busy = true);
    await setMealState(
      context,
      ref,
      planId: widget.planId!,
      meal: meal,
      state: meal.state == 'eaten' ? 'planned' : 'eaten',
      undo: meal.state != 'eaten',
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final meal = widget.meal;
    final skipped = meal.state == 'skipped';
    final eaten = meal.state == 'eaten';
    final faded = skipped || eaten;
    return SectionCard(
      onTap: widget.readOnly ? null : () => context.push('/meal/${meal.id}'),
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
              if (_canCheck && !skipped)
                _CheckButton(
                  on: eaten,
                  busy: _busy,
                  onTap: _toggle,
                  label: meal.label,
                )
              else if (!widget.readOnly)
                const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: TossColors.grey400,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Opacity(
            opacity: faded ? 0.5 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (skipped)
                  Text(
                    '안 먹은 끼니예요',
                    style: TossTextStyle.t6(color: AppColors.hint),
                  )
                else
                  for (final i in meal.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text(
                              i.name,
                              style: TossTextStyle.t6(color: AppColors.body),
                            ),
                          ),
                          if (i.amountText ?? i.amountLabel case final a?)
                            Text(
                              a,
                              style: TossTextStyle.st11(color: AppColors.hint),
                            ),
                        ],
                      ),
                    ),
                const SizedBox(height: 10),
                MacroLine(meal.totals),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 먹었어요 동그라미 (누르기 쉽게 48px 영역)
class _CheckButton extends StatelessWidget {
  const _CheckButton({
    required this.on,
    required this.busy,
    required this.onTap,
    required this.label,
  });

  final bool on;
  final bool busy;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: on ? '$label 기록 되돌리기' : '$label 먹었어요',
      child: InkResponse(
        onTap: busy ? null : onTap,
        radius: 24,
        child: SizedBox(
          width: 48,
          height: 36,
          child: Center(
            child: busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : AnimatedContainer(
                    duration: TossDuration.fast,
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on ? TossColors.green500 : Colors.transparent,
                      border: Border.all(
                        color: on ? TossColors.green500 : TossColors.grey300,
                        width: 2,
                      ),
                    ),
                    child: on
                        ? const Icon(Icons.check, size: 18, color: Colors.white)
                        : null,
                  ),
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
