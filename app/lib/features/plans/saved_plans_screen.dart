import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/plan_state.dart';

final plansListProvider = FutureProvider.autoDispose<List<PlanSummary>>(
  (ref) => ref.read(repositoryProvider).plans(),
);

/// 식단을 지울지 묻고, 지우면 목록을 새로 읽어요. 저장한 식단 화면과 식단표 화면에서 같이 써요.
/// 보던 식단을 지우면 남은 식단 중 가장 최근 것을 보여줘요 (없으면 빈 화면).
Future<bool> confirmDeletePlan(
  BuildContext context,
  WidgetRef ref, {
  required String planId,
  required DateTime startDate,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('식단을 지울까요?'),
      content: Text(
        '${mdKo(startDate)}부터의 식단과 장보기 목록이 사라져요. '
        '지워도 이번 주에 만들 수 있는 식단 횟수는 돌아오지 않아요.',
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: dialogActions(
        context: context,
        cancel: '취소',
        confirm: '지우기',
        danger: true,
        onConfirm: () => Navigator.pop(context, true),
      ),
    ),
  );
  if (ok != true) return false;
  try {
    await ref.read(currentPlanProvider.notifier).delete(planId);
    ref.invalidate(plansListProvider);
    if (context.mounted) showSnack(context, '식단을 지웠어요.');
    return true;
  } on Object catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

/// 10. 저장한 식단: 지난 식단 목록과 다시 보기
class SavedPlansScreen extends ConsumerWidget {
  const SavedPlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(plansListProvider);
    final currentId = ref.watch(currentPlanProvider).value?.plan.id;
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('저장한 식단'),
      ),
      body: switch (plans) {
        AsyncData(:final value) when value.isEmpty => const EmptyState(
          emoji: '🗂️',
          title: '아직 만든 식단이 없어요.',
          description: '식단을 만들면 여기에 차곡차곡 모여요.',
        ),
        AsyncData(:final value) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(plansListProvider),
          child: ListView(
            padding: const EdgeInsets.only(top: 4, bottom: 24),
            children: [
              SectionCard(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    for (final p in value)
                      _PlanRow(plan: p, current: p.id == currentId),
                  ],
                ),
              ),
            ],
          ),
        ),
        AsyncError(:final error) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(plansListProvider),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _PlanRow extends ConsumerWidget {
  const _PlanRow({required this.plan, required this.current});

  final PlanSummary plan;
  final bool current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = plan;
    final end = p.startDate.add(Duration(days: p.days - 1));
    final failed = p.status == 'failed';
    return InkWell(
      onTap: p.status != 'ready'
          ? null
          : () async {
              await ref.read(currentPlanProvider.notifier).select(p.id);
              if (context.mounted) context.go('/plan');
            },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: current ? AppColors.primaryWeak : AppColors.fill,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                p.period == 'month'
                    ? Icons.calendar_month
                    : Icons.view_week_outlined,
                size: 22,
                color: current ? AppColors.primary : TossColors.grey500,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${mdKo(p.startDate)} ~ ${mdKo(end)} '
                    '${p.period == 'month' ? '한 달' : '일주일'} 식단',
                    style: TossTextStyle.t6(
                      color: AppColors.title,
                      weight: TossFontWeight.semiBold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    current ? '${_status(p.status)} · 보는 중' : _status(p.status),
                    style: TossTextStyle.st11(
                      color: failed
                          ? AppColors.danger
                          : current
                          ? AppColors.primary
                          : AppColors.sub,
                    ),
                  ),
                ],
              ),
            ),
            if (p.status != 'generating')
              IconButton(
                tooltip: '식단 지우기',
                icon: const Icon(
                  Icons.delete_outline,
                  color: TossColors.grey400,
                ),
                onPressed: () => confirmDeletePlan(
                  context,
                  ref,
                  planId: p.id,
                  startDate: p.startDate,
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _status(String s) => switch (s) {
    'ready' => '완료',
    'failed' => '만들기 실패',
    _ => '만드는 중',
  };
}
