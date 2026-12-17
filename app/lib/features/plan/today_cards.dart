import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/storage/local_store.dart';
import '../../core/time/clock.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'meal_actions.dart';
import 'plan_state.dart';

// ── 연속 기록 ─────────────────────────────────────────────────────

/// 끼니를 모두 기록한 날 (먹음·안 먹음 어느 쪽이든 기록이에요)
bool dayRecorded(PlanDay d) =>
    d.meals.isNotEmpty &&
    d.meals.every((m) => m.state == 'eaten' || m.state == 'skipped');

DateTime _dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// 오늘(아직 다 안 했으면 어제)부터 거꾸로 이어진 기록한 날 수
int streakDays(Set<String> recorded, DateTime now) {
  var d = _dateOnly(now);
  if (!recorded.contains(_ymd(d))) d = d.subtract(const Duration(days: 1));
  var n = 0;
  while (recorded.contains(_ymd(d))) {
    n++;
    d = d.subtract(const Duration(days: 1));
  }
  return n;
}

/// 기록한 날은 기기에 모아 둬요 (식단이 바뀌어도 연속 기록이 이어지게).
/// 날짜만 두고 무엇을 먹었는지는 두지 않아요.
final streakProvider = Provider<int>((ref) {
  final store = ref.watch(localStoreProvider);
  final now = ref.watch(clockProvider)();
  final saved = store.getJson(Keys.recordDays);
  final days = {for (final d in (saved?['days'] as List?) ?? []) d as String};
  final plan = ref.watch(currentPlanProvider).value?.plan;
  if (plan != null) {
    final before = days.length;
    final changed = <String>{};
    for (final d in plan.days) {
      if (d.date.isAfter(now)) continue;
      final key = _ymd(d.date);
      if (dayRecorded(d)) {
        if (days.add(key)) changed.add(key);
      } else if (days.remove(key)) {
        changed.add(key);
      }
    }
    if (changed.isNotEmpty || days.length != before) {
      // 오래된 날은 버려요 (최근 60일이면 충분해요).
      final keep = (days.toList()..sort()).reversed.take(60).toList();
      unawaited(store.setJson(Keys.recordDays, {'days': keep}));
    }
  }
  return streakDays(days, now);
});

class _StreakChip extends StatelessWidget {
  const _StreakChip(this.days);

  final int days;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: TossColors.orange50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.local_fire_department,
            size: 14,
            color: TossColors.orange500,
          ),
          const SizedBox(width: 2),
          Text(
            '$days일 연속 기록',
            style: TossTextStyle.st12(
              color: TossColors.orange600,
              weight: TossFontWeight.semiBold,
            ),
          ),
        ],
      ),
    );
  }
}

// ── 오늘: 다음 끼니 ────────────────────────────────────────────────

/// 오늘 탭 맨 위: 다음에 먹을 끼니 하나를 크게 보여 주고 바로 기록해요.
/// 오늘 끼니를 다 기록했으면 칭찬과 연속 기록을 보여 줘요.
class TodayCard extends ConsumerStatefulWidget {
  const TodayCard({super.key, required this.day, required this.planId});

  final PlanDay day;
  final String planId;

  @override
  ConsumerState<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends ConsumerState<TodayCard> {
  bool _busy = false;

  Meal? get _next {
    for (final m in widget.day.meals) {
      if (m.state == 'planned' || m.state == 'locked') return m;
    }
    return null;
  }

  Future<void> _eat(Meal meal) async {
    setState(() => _busy = true);
    await setMealState(
      context,
      ref,
      planId: widget.planId,
      meal: meal,
      state: 'eaten',
      undo: true,
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final streak = ref.watch(streakProvider);
    final next = _next;
    if (next == null) {
      return SectionCard(
        child: Row(
          children: [
            const Icon(Icons.check_circle, color: AppColors.success, size: 28),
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
    final names = [
      for (final i in next.items)
        [i.name, i.amountText].whereType<String>().join(' '),
    ].join(', ');
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/meal/${next.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    '다음 끼니 · ${next.label}',
                    style: TossTextStyle.st11(
                      color: AppColors.primary,
                      weight: TossFontWeight.semiBold,
                    ),
                  ),
                  const Spacer(),
                  if (streak >= 2) _StreakChip(streak),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                names,
                style: TossTextStyle.t5(
                  color: AppColors.title,
                  weight: TossFontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${fmt(next.totals.kcal)}kcal · 단백질 ${fmt(next.totals.proteinG)}g',
                style: TossTextStyle.st11(color: AppColors.sub),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => context.push('/meal/${next.id}/edit'),
                      child: const Text('다르게 먹었어요'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: _busy ? null : () => _eat(next),
                      child: const Text('먹었어요'),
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
}

// ── 식단 끝: 리포트와 이어서 만들기 ─────────────────────────────────

/// 이어서 만들면 넘겨 쓸 남은 재료. 못 받아도 안내는 그대로 보여 줘요.
final nextLeftoversProvider = FutureProvider.autoDispose
    .family<NextLeftovers?, String>((ref, planId) async {
      try {
        return await ref.read(repositoryProvider).nextLeftovers(planId);
      } catch (_) {
        return null;
      }
    });

/// 식단 리포트: 기록한 날과 단백질 목표를 채운 날
class PlanReport {
  const PlanReport({
    required this.days,
    required this.recordedDays,
    required this.proteinDays,
  });

  factory PlanReport.of(Plan plan, DateTime now) {
    var recorded = 0;
    var protein = 0;
    for (final d in plan.days) {
      if (d.date.isAfter(now)) continue;
      if (dayRecorded(d)) recorded++;
      final eaten = eatenTotals(d);
      if (eaten != null && eaten.proteinG >= d.targets.proteinG - 0.5) {
        protein++;
      }
    }
    return PlanReport(
      days: plan.days.length,
      recordedDays: recorded,
      proteinDays: protein,
    );
  }

  final int days;
  final int recordedDays;
  final int proteinDays;
}

/// 마지막 날이거나 끝난 식단이면 true
bool planEnding(Plan plan, DateTime now) =>
    !plan.days.last.date.isAfter(_dateOnly(now));

String leftoverText(List<Leftover> items) {
  final shown = items.take(3).map((i) => '${i.name} ${fmt(i.grams)}g');
  final more = items.length > 3 ? ' 등 ${items.length}가지' : '';
  return '${shown.join(', ')}$more';
}

/// 식단 마지막 날부터 보여 줘요: 이번 식단 리포트 + 남은 재료로 이어서 만들기.
class PlanEndCard extends ConsumerWidget {
  const PlanEndCard({super.key, required this.plan});

  final Plan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final lastDay = _dateOnly(plan.days.last.date) == _dateOnly(now);
    final report = PlanReport.of(plan, now);
    final leftovers = ref.watch(nextLeftoversProvider(plan.id)).value;
    final items = leftovers?.items ?? const <Leftover>[];
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        color: AppColors.primaryWeak,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            lastDay ? '오늘이 식단 마지막 날이에요' : '식단이 끝났어요',
            style: TossTextStyle.t5(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            report.recordedDays == 0
                ? '끼니마다 동그라미만 눌러도 남은 끼니 양을 맞춰 드려요.'
                : '기록 ${report.recordedDays}/${report.days}일 · '
                      '단백질 목표 ${report.proteinDays}일 달성',
            style: TossTextStyle.st11(color: AppColors.body),
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '남은 ${leftoverText(items)}부터 써서 다음 식단을 짜요.',
              style: TossTextStyle.st11(color: AppColors.body),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => context.push('/create'),
            child: const Text('다음 식단 이어서 만들기'),
          ),
        ],
      ),
    );
  }
}
