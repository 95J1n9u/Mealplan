import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/notify/meal_times.dart';
import '../../core/time/clock.dart';
import '../../core/ui/blue_header.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plans/saved_plans_screen.dart';
import '../coach/coach_button.dart';
import '../diary/photo_add.dart';
import 'extra_food_screen.dart';
import 'meal_actions.dart';
import 'meal_photos.dart';
import 'plan_state.dart';
import 'recent_meals.dart';
import 'reminder_prompt.dart';
import 'today_cards.dart';

/// 식단표: 파란 머리(날짜, 남은 열량, 탄단지) + 끼니 카드.
/// 지금 먹을 끼니는 파란 테두리로 강조하고 바로 기록해요.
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
        description: '목표에 맞춘 식단을 만들어 볼까요?',
        action: FilledButton(
          onPressed: () => context.push('/create'),
          child: const Text('첫 식단 만들기'),
        ),
      ),
    );
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

class _PlanTabs extends ConsumerWidget {
  const _PlanTabs({required this.view});

  final PlanView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = view.plan;
    final now = ref.watch(clockProvider)();
    return DefaultTabController(
      key: ValueKey(plan.id),
      length: plan.days.length,
      initialIndex: initialDayIndex(plan, now),
      child: Scaffold(
        backgroundColor: AppColors.page,
        body: CoachTipArea(
          enabled: !view.offline,
          child: Column(
            children: [
              _PlanHeader(view: view),
              if (view.offline) const OfflineBanner(),
              // 저장한 식단을 먼저 보여 주는 동안 새로 받는 중이라는 표시
              Container(
                color: AppColors.primary,
                height: 2,
                child: view.syncing
                    ? const LinearProgressIndicator(
                        minHeight: 2,
                        color: Colors.white,
                        backgroundColor: AppColors.primary,
                      )
                    : null,
              ),
              Expanded(
                child: _ScrollShadow(
                  child: TabBarView(
                    children: [
                      for (final d in plan.days)
                        RefreshIndicator(
                          onRefresh: () =>
                              ref.read(currentPlanProvider.notifier).reload(),
                          child: DayView(
                            day: d,
                            plan: plan,
                            readOnly: view.offline,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 하루 목록을 내리면 파란 머리 아래에 옅은 그림자를 띄워요.
/// 파란 요약 칸이 머리 밑으로 들어가는 게 잘린 것처럼 보이지 않게, 겹쳐 지나간다는 걸 보여줘요.
class _ScrollShadow extends StatefulWidget {
  const _ScrollShadow({required this.child});

  final Widget child;

  @override
  State<_ScrollShadow> createState() => _ScrollShadowState();
}

class _ScrollShadowState extends State<_ScrollShadow> {
  bool _scrolled = false;

  bool _onScroll(ScrollNotification n) {
    // 세로 목록만 봐요 (날짜를 넘기는 가로 넘김은 빼요).
    if (n.metrics.axis != Axis.vertical) return false;
    final scrolled = n.metrics.pixels > 4;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 14,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _scrolled ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x4D000000), Color(0x00000000)],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 파란 머리: 제목, 연속 기록, 새 식단·더 보기, 날짜 버튼
class _PlanHeader extends ConsumerWidget {
  const _PlanHeader({required this.view});

  final PlanView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = view.plan;
    final streak = ref.watch(streakProvider);
    final controller = DefaultTabController.of(context);
    final now = ref.watch(clockProvider)();
    final tags = [
      if (plan.generator == 'llm') 'AI 추천',
      if (plan.mealPrep != null) '밀프렙 ${plan.mealPrep!.batchDays}일분',
      if (plan.lunchbox) '점심 도시락',
      if (plan.easyCooking) '쉬운 요리',
    ];
    final first = plan.ownDays.first.date;
    final last = plan.ownDays.last.date;
    return BlueHeader(
      title: '${periodKo(plan.period)} 식단',
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
      chip: streak >= 1
          ? HeaderChip('$streak일 연속', icon: Icons.local_fire_department)
          : null,
      actions: [
        CoachHeaderButton(enabled: !view.offline),
        HeaderIconButton(
          tooltip: '새 식단 만들기',
          icon: Icons.add,
          onPressed: view.offline ? null : () => context.push('/create'),
        ),
        // 지우기처럼 되돌릴 수 없는 일은 바로 누르지 않게 메뉴 안에 둬요.
        PopupMenuButton<String>(
          tooltip: '더 보기',
          enabled: !view.offline,
          icon: Icon(
            Icons.more_vert,
            color: view.offline ? Colors.white54 : Colors.white,
          ),
          onSelected: (v) => switch (v) {
            'saved' => context.push('/history'),
            'roulette' => context.push('/roulette'),
            _ => confirmDeletePlan(
              context,
              ref,
              planId: plan.id,
              startDate: plan.startDate,
            ),
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'roulette', child: Text('외식 메뉴 룰렛')),
            PopupMenuItem(value: 'saved', child: Text('지난 식단 보기')),
            PopupMenuItem(value: 'delete', child: Text('이 식단 지우기')),
          ],
        ),
      ],
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text(
            ['${mdKo(first)} ~ ${mdKo(last)}', ...tags].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TossTextStyle.st11(color: Colors.white70),
          ),
        ),
        const SizedBox(height: 12),
        AnimatedBuilder(
          animation: controller,
          builder: (context, _) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(right: 12, bottom: 12),
            child: Row(
              children: [
                for (var i = 0; i < plan.days.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _DayButton(
                      day: plan.days[i],
                      selected: controller.index == i,
                      today: _sameDay(plan.days[i].date, now),
                      onTap: () => controller.animateTo(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DayButton extends StatelessWidget {
  const _DayButton({
    required this.day,
    required this.selected,
    required this.today,
    required this.onTap,
  });

  final PlanDay day;
  final bool selected;
  final bool today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? headerDeep : Colors.white;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? Colors.white : headerDeep,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 46, minHeight: 58),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  today ? '오늘' : weekdayKo(day.date),
                  style: TossTextStyle.st12(
                    color: fg,
                    weight: TossFontWeight.medium,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${day.date.day}',
                  style: TossTextStyle.t6(
                    color: fg,
                    weight: TossFontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 하루: 파란 요약(남은 열량, 탄단지) + 끼니 카드들
class DayView extends ConsumerWidget {
  const DayView({
    super.key,
    required this.day,
    required this.plan,
    this.readOnly = false,
  });

  final PlanDay day;
  final Plan plan;
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final today = _sameDay(day.date, now);
    Meal? next;
    if (today && !readOnly) {
      for (final m in day.meals) {
        if (m.state == 'planned' ||
            m.state == 'locked' ||
            (m.state == 'log' && m.items.isEmpty)) {
          next = m;
          break;
        }
      }
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        DaySummary(day: day),
        const SizedBox(height: 12),
        if (!readOnly && planEnding(plan, now)) PlanEndCard(plan: plan),
        if (today && !readOnly && next == null) const _TodayDone(),
        for (final m in day.meals)
          MealCard(
            meal: m,
            day: day,
            planId: day.planId ?? plan.id,
            readOnly: readOnly,
            current: m.id == next?.id,
          ),
        if (!readOnly &&
            !day.date.isAfter(DateTime(now.year, now.month, now.day)))
          _ExtraFoods(day: day),
        if (!readOnly && today && next != null) const _RouletteCard(),
        // 간식 권고·입맛·알림 안내는 오늘 메뉴를 가리지 않게 끼니 아래에 둬요
        if (!readOnly &&
            day.advice != null &&
            !day.date.isBefore(DateTime(now.year, now.month, now.day)))
          AdviceCard(day: day, planId: day.planId ?? plan.id),
        if (!readOnly && today) const TasteNudgeCard(),
        if (!readOnly && !planEnding(plan, now)) const ReminderPrompt(),
      ],
    );
  }
}

/// 오늘 끼니를 다 기록했을 때: 칭찬과 연속 기록
class _TodayDone extends ConsumerWidget {
  const _TodayDone();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streak = ref.watch(streakProvider);
    return SectionCard(
      child: Row(
        children: [
          const Mascot(mood: MascotMood.proud, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '오늘 기록 끝!',
                  style: TossTextStyle.t5(
                    color: AppColors.title,
                    weight: TossFontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  streak >= 2
                      ? '$streak일째 빠짐없이 기록하고 있어요. 내일도 이어 가요.'
                      : '내일도 기록하면 연속 기록이 시작돼요.',
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 파란 요약: 남은 열량과 탄단지 남은 양. 누르면 자세한 막대와 한마디가 펼쳐져요.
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
    final ate = eaten ?? Nutrition.zero;
    final done = day.meals
        .where((m) => m.state == 'eaten' || m.state == 'skipped')
        .length;
    final t = day.totals;
    final g = day.targets;
    final leftKcal = (g.kcal - ate.kcal).round();
    // 아직 안 적은 "먹고 기록" 끼니가 있으면 식단 합계가 목표보다 적은 게 당연해요
    final waiting = day.meals.any((m) => m.state == 'log' && m.items.isEmpty);
    String left(double target, double had, {bool protein = false}) {
      final r = (target - had).round();
      if (r > 0) return '${r}g 남음';
      if (protein || r == 0) return '다 채웠어요';
      return '${-r}g 넘음';
    }

    double ratio(double had, double target) =>
        target <= 0 ? 0 : (had / target).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _open = !_open),
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            leftKcal >= 0 ? '남은 열량' : '목표보다 더 먹은 열량',
                            style: TossTextStyle.st11(color: Colors.white70),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${leftKcal.abs()} kcal',
                            style: TossTextStyle.t2(
                              color: Colors.white,
                              weight: TossFontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    HeaderChip(
                      '$done/${day.meals.length}끼 기록',
                      icon: _open ? Icons.expand_less : Icons.expand_more,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (waiting)
                  Text(
                    '목표 ${fmt(g.kcal)}kcal 중 식단 ${fmt(t.kcal)}kcal, 나머지는 먹고 기록해요',
                    style: TossTextStyle.st12(color: Colors.white70),
                  )
                else
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          // 식단에 없는 음식까지 더한 날은 "합계"
                          '${day.extras.isEmpty ? '식단' : '합계'} ${fmt(t.kcal)} / 목표 ${fmt(g.kcal)}kcal',
                          style: TossTextStyle.st12(color: Colors.white70),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        day.withinTolerance ? '목표 범위 안' : '목표와 차이 있음',
                        style: TossTextStyle.st12(
                          color: Colors.white,
                          weight: TossFontWeight.semiBold,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 14),
                HeaderTiles(
                  tiles: [
                    HeaderTile(
                      label: '단백질',
                      value: left(g.proteinG, ate.proteinG, protein: true),
                      progress: ratio(ate.proteinG, g.proteinG),
                      color: MacroColors.protein,
                    ),
                    HeaderTile(
                      label: '탄수화물',
                      value: left(g.carbG, ate.carbG),
                      progress: ratio(ate.carbG, g.carbG),
                      color: MacroColors.carb,
                    ),
                    HeaderTile(
                      label: '지방',
                      value: left(g.fatG, ate.fatG),
                      progress: ratio(ate.fatG, g.fatG),
                      color: MacroColors.fat,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: TossDuration.fast,
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : SectionCard(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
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
      _
          when !day.withinTolerance &&
              day.extras.isNotEmpty &&
              day.totals.kcal > day.targets.kcal =>
        (
          MascotMood.basic,
          '더 먹은 음식까지 하면 목표보다 조금 많아요. 이런 날도 있어요. 다음 끼니부터 다시 식단대로 가요.',
        ),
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

/// 끼니 카드. 왼쪽 동그라미를 눌러 바로 "먹었어요"로 기록해요.
/// 지금 먹을 끼니(current)는 파란 테두리와 기록 버튼을 보여 줘요.
class MealCard extends ConsumerStatefulWidget {
  const MealCard({
    super.key,
    required this.meal,
    this.day,
    this.planId,
    this.readOnly = false,
    this.current = false,
  });

  final Meal meal;
  final PlanDay? day;
  final String? planId;
  final bool readOnly;
  final bool current;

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

  Future<void> _set(String state, {List<MealItemInput>? items}) async {
    final meal = widget.meal;
    if (state == 'skipped') {
      if (!await confirmSkip(context, ref, meal) || !mounted) return;
    }
    setState(() => _busy = true);
    await setMealState(
      context,
      ref,
      planId: widget.planId!,
      meal: meal,
      state: state,
      undo: state == 'eaten',
      items: items,
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final meal = widget.meal;
    final skipped = meal.state == 'skipped';
    final eaten = meal.state == 'eaten';
    final custom = meal.items.any((i) => i.isCustom);
    final day = widget.day;
    // 체크하지 않고 지나간 끼니는 먹은 걸로 치지 않아요. 뒤늦게 체크하라고 알려 줘요.
    final missed = day != null && isPastDay(day, ref.watch(clockProvider)());
    final status = switch (meal.state) {
      'eaten' when custom => ' · 다르게 먹었어요',
      'eaten' => ' · 먹었어요',
      'skipped' => ' · 안 먹었어요',
      _ when missed => ' · 기록 안 했어요',
      'locked' => ' · 고정',
      'log' => ' · 먹고 기록',
      _ => '',
    };
    final logPending = meal.state == 'log' && meal.items.isEmpty;
    final current = widget.current;
    final readOnlyCard = widget.readOnly;
    final leading = _canCheck && !skipped && !logPending
        ? _CheckButton(
            on: eaten,
            busy: _busy,
            current: current,
            onTap: () => _set(eaten ? 'planned' : 'eaten'),
            label: meal.label,
          )
        : _StaticDot(done: eaten || skipped);
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(8, 14, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              leading,
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            meal.label,
                            style: TossTextStyle.t6(
                              color: current
                                  ? AppColors.primary
                                  : AppColors.title,
                              weight: TossFontWeight.bold,
                            ),
                          ),
                          // 설정에서 식사 시간을 정했으면 시각도 보여 줘요
                          if (ref.watch(mealTimesProvider).chosen(meal.label)
                              case final t?) ...[
                            const SizedBox(width: 6),
                            Text(
                              clockText(t),
                              style: TossTextStyle.st11(color: AppColors.hint),
                            ),
                          ],
                          Expanded(
                            child: Text(
                              status,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TossTextStyle.st11(
                                color: eaten
                                    ? TossColors.green600
                                    : AppColors.sub,
                                weight: TossFontWeight.semiBold,
                              ),
                            ),
                          ),
                          Text(
                            '${fmt(meal.totals.kcal)}kcal',
                            style: TossTextStyle.st11(
                              color: AppColors.sub,
                              weight: TossFontWeight.semiBold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (skipped)
                        Text(
                          '안 먹은 끼니예요',
                          style: TossTextStyle.t6(color: AppColors.hint),
                        )
                      else if (logPending)
                        Text(
                          wrapByWords('메뉴를 정해 두지 않은 끼니예요. 드신 뒤 메뉴만 골라 주세요.'),
                          style: TossTextStyle.t6(color: AppColors.hint),
                        )
                      else
                        for (final i in meal.items)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Expanded(
                                  child: Text(
                                    i.name,
                                    style: TossTextStyle.t6(
                                      color: AppColors.body,
                                    ),
                                  ),
                                ),
                                if (i.amountLabel case final a?)
                                  Text(
                                    a,
                                    style: TossTextStyle.st11(
                                      color: AppColors.hint,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      if (!skipped && !logPending) ...[
                        const SizedBox(height: 8),
                        MacroLine(meal.totals, showKcal: false),
                        if (meal.cost case final c?) ...[
                          const SizedBox(height: 2),
                          Text(
                            '재료비 ${c.label}',
                            style: TossTextStyle.st12(color: AppColors.hint),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (widget.planId != null && widget.day != null)
            _MealPhotoBox(
              meal: meal,
              day: widget.day!,
              canAdd: _canCheck && !skipped,
            ),
          // 최근에 먹은 걸 누르면 찾지 않고 한 번에 기록해요 (먹고 기록 끼니)
          if (current && !readOnlyCard && logPending)
            if (ref.watch(recentMealsProvider(meal.label)).value
                case final recent? when recent.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(52, 12, 0, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '최근 먹은 것 · 누르면 바로 기록돼요',
                      style: TossTextStyle.st13(color: AppColors.hint),
                    ),
                    RecentMealList(
                      meals: recent.take(3).toList(),
                      onTap: _busy
                          ? null
                          : (m) => _set(
                              'eaten',
                              items: [for (final i in m.items) i.toInput()],
                            ),
                    ),
                  ],
                ),
              ),
          if (!current && logPending && _canCheck) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(left: 52),
              child: _PickChip(
                label: '먹은 메뉴 고르기',
                onTap: _busy
                    ? null
                    : () => context.push('/meal/${meal.id}/edit'),
              ),
            ),
          ],
          if (current && !readOnlyCard) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(left: 52),
              child: _QuickLog(
                busy: _busy,
                logPending: logPending,
                onEdit: () => context.push('/meal/${meal.id}/edit'),
                onOut: () => context.push('/meal/${meal.id}/edit?out=1'),
                onSkip: () => _set('skipped'),
              ),
            ),
          ],
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: current
              ? const BorderSide(color: AppColors.primary, width: 2)
              : BorderSide.none,
        ),
        child: widget.readOnly
            ? body
            : InkWell(
                onTap: () => context.push('/meal/${meal.id}'),
                child: body,
              ),
      ),
    );
  }
}

/// 지금 먹을 끼니의 간단 기록. 체크한 끼니만 먹은 걸로 세요.
/// 동그라미를 누르면 먹었어요, 다르게 먹었거나 안 먹었을 때만 아래 글자를 눌러요.
class _QuickLog extends StatelessWidget {
  const _QuickLog({
    required this.busy,
    required this.logPending,
    required this.onEdit,
    required this.onOut,
    required this.onSkip,
  });

  final bool busy;
  final bool logPending;

  /// 밖에서 먹었어요: 짜 준 메뉴는 비우고 바로 사진·검색으로 가요
  final VoidCallback onOut;

  final VoidCallback onEdit;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, VoidCallback onTap, {bool strong = false}) =>
        _PickChip(label: label, strong: strong, onTap: busy ? null : onTap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (logPending)
              chip('먹은 메뉴 고르기', onEdit, strong: true)
            else ...[
              chip('다르게 먹었어요', onEdit),
              chip('밖에서 먹었어요', onOut),
            ],
            chip('안 먹었어요', onSkip),
          ],
        ),
        if (!logPending) ...[
          const SizedBox(height: 6),
          Text(
            wrapByWords('먹었으면 동그라미를 눌러 주세요. 체크한 끼니만 합계에 들어가요.'),
            style: TossTextStyle.st13(color: AppColors.hint),
          ),
        ],
      ],
    );
  }
}

/// 끼니 카드 안 둥근 버튼 (다르게 먹었어요, 먹은 메뉴 고르기 …)
class _PickChip extends StatelessWidget {
  const _PickChip({
    required this.label,
    required this.onTap,
    this.strong = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      heightFactor: 1,
      child: Material(
        color: strong ? AppColors.primary : AppColors.page,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Text(
              label,
              style: TossTextStyle.st12(
                color: strong ? Colors.white : AppColors.body,
                weight: TossFontWeight.semiBold,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 끼니 카드의 사진 칸: 없으면 "사진 넣기", 있으면 사진. 넣은 사진은 기록 탭에 모여요 (이 폰에만 있어요)
class _MealPhotoBox extends ConsumerWidget {
  const _MealPhotoBox({
    required this.meal,
    required this.day,
    required this.canAdd,
  });

  final Meal meal;
  final PlanDay day;

  /// 사진이 없을 때 "사진 넣기"를 보여 줄지 (오늘과 지난 날의 끼니)
  final bool canAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = ref.watch(mealPhotoProvider(meal.id))?.path;
    if (path == null && !canAdd) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(52, 12, 0, 0),
      child: path == null
          ? _AddPhotoButton(
              label: '사진 넣기',
              semantics: '${meal.label} 사진 넣기',
              onTap: () => addMealPhoto(context, ref, day: day, meal: meal),
            )
          : Semantics(
              button: true,
              label: '${meal.label} 사진 보기',
              child: GestureDetector(
                onTap: () => context.push('/diary/${meal.id}'),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 2,
                    child: ColoredBox(
                      color: AppColors.fill,
                      child: Image.file(
                        File(path),
                        fit: BoxFit.cover,
                        cacheWidth: 900,
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// 옅은 회색 "사진 넣기" 버튼
class _AddPhotoButton extends StatelessWidget {
  const _AddPhotoButton({
    required this.label,
    required this.semantics,
    required this.onTap,
    this.icon = Icons.add_a_photo_outlined,
  });

  final IconData icon;
  final String label;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: AppColors.page,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: AppColors.sub),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: TossTextStyle.st11(
                      color: AppColors.body,
                      weight: TossFontWeight.semiBold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 밖에서 먹을 때: 외식 메뉴 룰렛으로 가는 한 줄
class _RouletteCard extends StatelessWidget {
  const _RouletteCard();

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
      onTap: () => context.push('/roulette'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '오늘 밖에서 먹나요?',
                  style: TossTextStyle.t6(
                    color: AppColors.title,
                    weight: TossFontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '외식 메뉴 룰렛 돌리기',
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: TossColors.grey300),
        ],
      ),
    );
  }
}

/// 식단에 없는 음식(간식, 야식 등). 음식을 고르면 하루 합계에 더하고, 사진만 남길 수도 있어요.
class _ExtraFoods extends ConsumerWidget {
  const _ExtraFoods({required this.day});

  final PlanDay day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = [
      for (final p in ref.watch(mealDiaryProvider).value ?? const <MealPhoto>[])
        if (p.id < 0 && _sameDay(p.date, day.date)) p,
    ];
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '식단에 없는 음식',
            style: TossTextStyle.t6(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          if (day.extras.isEmpty) ...[
            const SizedBox(height: 4),
            Text(
              wrapByWords('간식·야식·음료도 넣으면 하루 합계에 더해요.'),
              style: TossTextStyle.st11(color: AppColors.sub),
            ),
          ],
          const SizedBox(height: 12),
          for (final e in day.extras)
            _ExtraFoodRow(
              key: ValueKey(e.id),
              food: e,
              onRemove: () => removeExtraFood(context, ref, day: day, food: e),
            ),
          if (photos.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in photos)
                  Semantics(
                    button: true,
                    label: '${p.label} 사진 보기',
                    child: GestureDetector(
                      onTap: () => context.push('/diary/${p.id}'),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          File(p.path),
                          width: 72,
                          height: 72,
                          fit: BoxFit.cover,
                          cacheWidth: 216,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: _AddPhotoButton(
                  label: '음식 더하기',
                  semantics: '식단에 없는 음식 더하기',
                  icon: Icons.add,
                  onTap: () => openExtraFood(context, day),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _AddPhotoButton(
                  label: '사진 넣기',
                  semantics: '식단에 없는 음식 사진 넣기',
                  onTap: () => addMealPhoto(context, ref, day: day),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 더 먹은 음식 한 줄: 이름, 영양, 빼기
class _ExtraFoodRow extends StatefulWidget {
  const _ExtraFoodRow({super.key, required this.food, required this.onRemove});

  final ExtraFood food;
  final Future<void> Function() onRemove;

  @override
  State<_ExtraFoodRow> createState() => _ExtraFoodRowState();
}

class _ExtraFoodRowState extends State<_ExtraFoodRow> {
  bool _busy = false;

  Future<void> _remove() async {
    setState(() => _busy = true);
    await widget.onRemove();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.food.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TossTextStyle.t6(color: AppColors.body),
                ),
                const SizedBox(height: 2),
                MacroLine(widget.food.nutrition),
              ],
            ),
          ),
          IconButton(
            tooltip: '${widget.food.name} 빼기',
            onPressed: _busy ? null : _remove,
            icon: const Icon(Icons.close, size: 20, color: TossColors.grey400),
          ),
        ],
      ),
    );
  }
}

/// 단백질 간식 권고: 메뉴는 그대로 두고, 누르면 간식을 오늘 식단과 장보기에 더해요
class AdviceCard extends ConsumerStatefulWidget {
  const AdviceCard({super.key, required this.day, required this.planId});

  final PlanDay day;
  final String planId;

  @override
  ConsumerState<AdviceCard> createState() => _AdviceCardState();
}

class _AdviceCardState extends ConsumerState<AdviceCard> {
  bool _busy = false;

  Future<void> _add() async {
    setState(() => _busy = true);
    try {
      final day = await ref
          .read(repositoryProvider)
          .addSnack(widget.planId, widget.day.date);
      ref.read(currentPlanProvider.notifier).replaceDay(day);
      if (mounted) showSnack(context, '간식을 더했어요. 장보기 목록에도 넣었어요.');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final advice = widget.day.advice!;
    return SectionCard(
      child: Row(
        children: [
          Expanded(
            child: Text(
              wrapByWords(advice.message),
              style: TossTextStyle.st11(color: AppColors.body),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: _busy ? null : _add,
            child: const Text('간식 더하기'),
          ),
        ],
      ),
    );
  }
}

/// 아직 기록할 수 없는 끼니(내일 이후)의 회색 동그라미
class _StaticDot extends StatelessWidget {
  const _StaticDot({required this.done});

  final bool done;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 36,
      child: Center(
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? TossColors.grey300 : AppColors.fill,
          ),
        ),
      ),
    );
  }
}

/// 먹었어요 동그라미 (누르기 쉽게 48px 영역)
class _CheckButton extends StatelessWidget {
  const _CheckButton({
    required this.on,
    required this.busy,
    required this.current,
    required this.onTap,
    required this.label,
  });

  final bool on;
  final bool busy;
  final bool current;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ring = on
        ? TossColors.green500
        : current
        ? AppColors.primary
        : TossColors.grey300;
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
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on ? TossColors.green500 : Colors.transparent,
                      border: Border.all(color: ring, width: 2),
                    ),
                    child: on
                        ? const Icon(Icons.check, size: 17, color: Colors.white)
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
