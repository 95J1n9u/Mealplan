import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/storage/local_store.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/widgets.dart';
import '../plan/plan_state.dart';

class ShoppingView {
  const ShoppingView(this.list, {this.offline = false});
  final ShoppingList list;
  final bool offline;
}

/// 지금 식단의 장보기 목록. 오프라인이면 저장한 사본을 보여줘요.
class ShoppingController extends AsyncNotifier<ShoppingView?> {
  @override
  Future<ShoppingView?> build() async {
    final plan = await ref.watch(currentPlanProvider.future);
    if (plan == null) return null;
    final id = plan.plan.id;
    final store = ref.read(localStoreProvider);
    try {
      final (list, raw) = await ref.read(repositoryProvider).shopping(id);
      await store.setJson(Keys.shoppingCache(id), raw);
      return ShoppingView(list);
    } on ApiException catch (e) {
      final cached = store.getJson(Keys.shoppingCache(id));
      if (e.isOffline && cached != null) {
        return ShoppingView(ShoppingList.fromJson(cached), offline: true);
      }
      rethrow;
    }
  }

  /// 체크는 화면에 먼저 반영하고, 실패하면 되돌려요.
  Future<void> toggle(ShoppingItem item) async {
    final v = state.value;
    if (v == null) return;
    _apply(item.id, !item.checked);
    try {
      await ref
          .read(repositoryProvider)
          .checkShopping(v.list.planId, item.id, !item.checked);
    } catch (_) {
      _apply(item.id, item.checked);
      rethrow;
    }
  }

  void _apply(int id, bool checked) {
    final v = state.value;
    if (v == null) return;
    ShoppingItem fix(ShoppingItem i) =>
        i.id == id ? i.copyWith(checked: checked) : i;
    final list = ShoppingList(
      planId: v.list.planId,
      weeks: [
        for (final w in v.list.weeks)
          ShoppingWeek(
            weekIndex: w.weekIndex,
            aisles: [
              for (final a in w.aisles)
                AisleGroup(
                  code: a.code,
                  name: a.name,
                  items: a.items.map(fix).toList(),
                ),
            ],
            pantry: w.pantry.map(fix).toList(),
          ),
      ],
    );
    state = AsyncData(ShoppingView(list, offline: v.offline));
  }
}

final shoppingProvider =
    AsyncNotifierProvider<ShoppingController, ShoppingView?>(
      ShoppingController.new,
    );

/// 9. 장보기 목록: 진열대별 묶음, 체크, 집에 있는지 확인 칸, 남는 양 표시
class ShoppingScreen extends ConsumerStatefulWidget {
  const ShoppingScreen({super.key});

  @override
  ConsumerState<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends ConsumerState<ShoppingScreen> {
  int _week = 0;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(shoppingProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('장보기 목록')),
      body: switch (s) {
        AsyncData(value: final v?) => _body(v),
        AsyncData() => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('식단을 만들면 장보기 목록이 생겨요.'),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
                onPressed: () => context.push('/create'),
                child: const Text('식단 만들기'),
              ),
            ],
          ),
        ),
        AsyncError(:final error) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(shoppingProvider),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _body(ShoppingView v) {
    final weeks = v.list.weeks;
    if (weeks.isEmpty) {
      return const Center(child: Text('장보기 목록이 비어 있어요.'));
    }
    final w = weeks[_week.clamp(0, weeks.length - 1)];
    // 이제 필요 없는 줄과 조금만 쓰는 재료는 개수에서 빼요.
    final all = [
      for (final a in w.aisles)
        for (final i in a.items)
          if (!i.notNeeded && !i.minor) i,
    ];
    final minor = [
      for (final a in w.aisles)
        for (final i in a.items)
          if (i.minor) i,
    ];
    final done = all.where((i) => i.checked).length;
    return Column(
      children: [
        if (v.offline) const OfflineBanner(),
        if (weeks.length > 1)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (var i = 0; i < weeks.length; i++)
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: ChoiceChip(
                      label: Text('${weeks[i].weekIndex + 1}주차'),
                      selected: i == _week,
                      onSelected: (_) => setState(() => _week = i),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => ref.invalidate(shoppingProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                MascotBubble(
                  mood: all.isNotEmpty && done == all.length
                      ? MascotMood.proud
                      : MascotMood.cheer,
                  message: all.isNotEmpty && done == all.length
                      ? '장보기 끝! 이번 주도 든든하게 먹어요.'
                      : '진열대별로 모아 뒀어요. 담은 건 체크해 주세요.',
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      '$done / ${all.length} 담음',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: all.isEmpty ? 0 : done / all.length,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final a in w.aisles)
                  if (a.items.any((i) => !i.minor)) ...[
                    _section(a.name),
                    Card(
                      child: Column(
                        children: [
                          for (final i in a.items)
                            if (!i.minor)
                              _ItemTile(item: i, readOnly: v.offline),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                if (minor.isNotEmpty) ...[
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: ExpansionTile(
                      title: Text('조금만 쓰는 재료 ${minor.length}가지'),
                      subtitle: const Text(
                        '한 주에 30g도 안 써요. 집에 있거나 작은 포장이면 충분해요.',
                      ),
                      children: [
                        for (final i in minor)
                          _ItemTile(item: i, readOnly: v.offline),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (w.pantry.isNotEmpty) ...[
                  _section('집에 있는지 확인'),
                  Card(
                    child: Column(
                      children: [
                        for (final i in w.pantry)
                          _ItemTile(item: i, readOnly: v.offline, pantry: true),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _section(String name) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
    child: Text(
      name,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

class _ItemTile extends ConsumerWidget {
  const _ItemTile({
    required this.item,
    required this.readOnly,
    this.pantry = false,
  });

  final ShoppingItem item;
  final bool readOnly;
  final bool pantry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dim = item.checked || item.notNeeded;
    final sub = <String>[
      if (item.notNeeded)
        '이제 필요 없어요'
      else if (!pantry) ...[
        item.needG < 1 ? '필요 조금 (1g 미만)' : '필요 ${item.needG.round()}g',
        if ((item.leftoverG ?? 0) >= 1) '남는 양 ${item.leftoverG!.round()}g',
      ],
      if (item.status == 'leftover') '산 것 중 남음',
    ];
    return CheckboxListTile(
      value: item.checked,
      onChanged: readOnly || item.notNeeded
          ? null
          : (_) async {
              try {
                await ref.read(shoppingProvider.notifier).toggle(item);
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
      controlAffinity: ListTileControlAffinity.leading,
      title: Row(
        children: [
          Expanded(
            child: Text(
              item.name,
              style: TextStyle(
                decoration: dim ? TextDecoration.lineThrough : null,
                color: dim ? Colors.grey : null,
              ),
            ),
          ),
          if (!pantry && !item.notNeeded)
            Text(
              item.buyText,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: dim ? Colors.grey : null,
              ),
            ),
        ],
      ),
      subtitle: sub.isEmpty ? null : Text(sub.join(' · ')),
    );
  }
}
