import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/widgets.dart';
import '../plan/plan_state.dart';

final plansListProvider = FutureProvider.autoDispose<List<PlanSummary>>(
  (ref) => ref.read(repositoryProvider).plans(),
);

/// 10. 저장한 식단: 지난 식단 목록과 다시 보기
class SavedPlansScreen extends ConsumerWidget {
  const SavedPlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(plansListProvider);
    final currentId = ref.watch(currentPlanProvider).value?.plan.id;
    return Scaffold(
      appBar: AppBar(title: const Text('저장한 식단')),
      body: switch (plans) {
        AsyncData(:final value) when value.isEmpty => const Center(
          child: Text('아직 만든 식단이 없어요.'),
        ),
        AsyncData(:final value) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(plansListProvider),
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: value.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final p = value[i];
              final end = p.startDate.add(Duration(days: p.days - 1));
              final current = p.id == currentId;
              return Card(
                child: ListTile(
                  leading: Icon(
                    p.period == 'month'
                        ? Icons.calendar_month
                        : Icons.view_week_outlined,
                  ),
                  title: Text(
                    '${mdKo(p.startDate)} ~ ${mdKo(end)} '
                    '${p.period == 'month' ? '한 달' : '일주일'} 식단',
                  ),
                  subtitle: Text(_status(p.status)),
                  trailing: current
                      ? const Chip(label: Text('보는 중'))
                      : const Icon(Icons.chevron_right),
                  onTap: p.status != 'ready'
                      ? null
                      : () async {
                          await ref
                              .read(currentPlanProvider.notifier)
                              .select(p.id);
                          if (context.mounted) context.go('/plan');
                        },
                ),
              );
            },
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

  String _status(String s) => switch (s) {
    'ready' => '완료',
    'failed' => '만들기 실패',
    _ => '만드는 중',
  };
}
