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
import 'plan_state.dart';
import '../../core/ui/text_wrap.dart';

// ── 연속 기록 ─────────────────────────────────────────────────────

/// 끼니를 모두 기록한 날 (먹음·안 먹음 어느 쪽이든 기록이에요).
/// 지난 날의 짜 준 끼니는 기록하지 않았어도 식단대로 먹은 걸로 쳐요. 먹은 메뉴를 직접 고르는
/// 끼니(먹고 기록)는 골라야 기록이에요.
bool dayRecorded(PlanDay d, DateTime now) =>
    d.meals.isNotEmpty &&
    d.meals.every(
      (m) =>
          m.state == 'eaten' || m.state == 'skipped' || assumedEaten(d, m, now),
    );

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
      if (dayRecorded(d, now)) {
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
    for (final d in plan.ownDays) {
      if (d.date.isAfter(now)) continue;
      if (dayRecorded(d, now)) recorded++;
      final eaten = eatenTotals(d, now);
      if (eaten != null && eaten.proteinG >= d.targets.proteinG - 0.5) {
        protein++;
      }
    }
    return PlanReport(
      days: plan.ownDays.length,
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
                ? '끼니마다 동그라미만 누르면 기록이 쌓여요.'
                : '기록 ${report.recordedDays}/${report.days}일 · '
                      '단백질 목표 ${report.proteinDays}일 달성',
            style: TossTextStyle.st11(color: AppColors.body),
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              wrapByWords('남은 ${leftoverText(items)}부터 써서 다음 식단을 짜요.'),
              style: TossTextStyle.st11(color: AppColors.body),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => context.push('/create?quick=1'),
            child: const Text('다음 3일 식단 바로 만들기'),
          ),
          TextButton(
            onPressed: () => context.push('/create'),
            child: const Text('설정을 바꿔서 만들기'),
          ),
        ],
      ),
    );
  }
}

// ── 입맛 알려 주기 ─────────────────────────────────────────────

/// 입맛(좋아요·별로)을 아직 하나도 안 골랐는지. 못 읽으면 묻지 않아요.
final tasteEmptyProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    return (await ref.read(repositoryProvider).getTaste()).count == 0;
  } catch (_) {
    return false;
  }
});

/// 가입 때는 입맛을 묻지 않고, 첫 식단을 본 뒤에 여기서 권해요. 닫으면 다시 안 보여요.
class TasteNudgeCard extends ConsumerStatefulWidget {
  const TasteNudgeCard({super.key});

  @override
  ConsumerState<TasteNudgeCard> createState() => _TasteNudgeCardState();
}

class _TasteNudgeCardState extends ConsumerState<TasteNudgeCard> {
  late bool _hidden = ref
      .read(localStoreProvider)
      .getBool(Keys.tasteNudgeHidden);

  @override
  Widget build(BuildContext context) {
    if (_hidden || !(ref.watch(tasteEmptyProvider).value ?? false)) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '입맛을 알려 주실래요?',
                  style: TossTextStyle.t5(
                    color: AppColors.title,
                    weight: TossFontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  wrapByWords('좋아하는 메뉴를 몇 개만 골라 주시면 다음 식단부터 더 잘 맞춰 드려요.'),
                  style: TossTextStyle.st11(color: AppColors.body),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: () async {
                    await context.push('/taste');
                    ref.invalidate(tasteEmptyProvider);
                  },
                  child: const Text('1분이면 돼요'),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '닫기',
            onPressed: () {
              unawaited(
                ref
                    .read(localStoreProvider)
                    .setBool(Keys.tasteNudgeHidden, true),
              );
              setState(() => _hidden = true);
            },
            icon: const Icon(Icons.close, size: 20, color: TossColors.grey400),
          ),
        ],
      ),
    );
  }
}
