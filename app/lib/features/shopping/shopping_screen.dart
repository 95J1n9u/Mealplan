import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/storage/local_store.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/plan_state.dart';
import 'share_text.dart';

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
    // 넘겨받은 재료의 체크를 풀면 서버가 새로 살 줄로 다시 계산해요.
    if (item.carried && item.checked) ref.invalidateSelf();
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
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('장보기 목록'),
        actions: [
          if (s.value case final v?)
            if (v.list.weeks.isNotEmpty)
              IconButton(
                tooltip: '목록 보내기',
                icon: const Icon(Icons.ios_share),
                onPressed: () {
                  final weeks = v.list.weeks;
                  final w = weeks[_week.clamp(0, weeks.length - 1)];
                  SharePlus.instance.share(
                    ShareParams(text: shoppingShareText(w)),
                  );
                },
              ),
          const SizedBox(width: 4),
        ],
      ),
      body: switch (s) {
        AsyncData(value: final v?) => _body(v),
        AsyncData() => EmptyState(
          emoji: '🛍️',
          title: '아직 장보기 목록이 없어요',
          description: '식단을 만들면 장보기 목록이 생겨요.',
          action: SizedBox(
            width: 200,
            child: FilledButton(
              onPressed: () => context.push('/create'),
              child: const Text('식단 만들기'),
            ),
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
      return const EmptyState(emoji: '🛍️', title: '장보기 목록이 비어 있어요');
    }
    final w = weeks[_week.clamp(0, weeks.length - 1)];
    // 지난 식단에서 남은 재료는 따로 모아요. 살 것이 아니라 개수에서 빼요.
    final carried = [
      for (final a in w.aisles)
        for (final i in a.items)
          if (i.carried) i,
    ];
    // 이제 필요 없는 줄과 조금만 쓰는 재료는 개수에서 빼요.
    final all = [
      for (final a in w.aisles)
        for (final i in a.items)
          if (!i.notNeeded && !i.minor && !i.carried) i,
    ];
    final minor = [
      for (final a in w.aisles)
        for (final i in a.items)
          if (i.minor && !i.carried) i,
    ];
    final done = all.where((i) => i.checked).length;
    final finished = all.isNotEmpty && done == all.length;
    return Column(
      children: [
        if (v.offline) const OfflineBanner(),
        if (weeks.length > 1)
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (var i = 0; i < weeks.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 6, top: 4, bottom: 8),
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
              padding: const EdgeInsets.only(top: 4, bottom: 24),
              children: [
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  finished
                                      ? '장보기 끝! 이번 주도 든든하게 먹어요'
                                      : '진열대별로 모아 뒀어요',
                                  style: TossTextStyle.st11(
                                    color: AppColors.sub,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$done / ${all.length} 담음',
                                  style: TossTextStyle.t3(
                                    color: AppColors.title,
                                    weight: TossFontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Mascot(
                            mood: finished
                                ? MascotMood.proud
                                : MascotMood.cheer,
                            size: 64,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: all.isEmpty ? 0 : done / all.length,
                          minHeight: 8,
                          backgroundColor: AppColors.fill,
                        ),
                      ),
                    ],
                  ),
                ),
                if (carried.isNotEmpty)
                  SectionCard(
                    title: '지난 식단에서 남은 재료',
                    padding: const EdgeInsets.fromLTRB(20, 20, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 12, bottom: 4),
                          child: Text(
                            '남은 재료부터 쓰도록 식단 앞쪽에 넣었어요. '
                            '집에 없으면 체크를 풀어 주세요.',
                            style: TossTextStyle.st11(color: AppColors.sub),
                          ),
                        ),
                        for (final i in carried)
                          _ItemTile(item: i, readOnly: v.offline),
                      ],
                    ),
                  ),
                for (final a in w.aisles)
                  if (a.items.any((i) => !i.minor && !i.carried))
                    SectionCard(
                      title: a.name,
                      padding: const EdgeInsets.fromLTRB(20, 20, 8, 8),
                      child: Column(
                        children: [
                          for (final i in a.items)
                            if (!i.minor && !i.carried)
                              _ItemTile(item: i, readOnly: v.offline),
                        ],
                      ),
                    ),
                if (minor.isNotEmpty)
                  SectionCard(
                    padding: EdgeInsets.zero,
                    child: Theme(
                      data: Theme.of(context)
                          .copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: const EdgeInsets.fromLTRB(20, 6, 16, 6),
                        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
                        iconColor: TossColors.grey500,
                        collapsedIconColor: TossColors.grey500,
                        title: Text(
                          '조금만 쓰는 재료 ${minor.length}가지',
                          style: TossTextStyle.t5(
                            color: AppColors.title,
                            weight: TossFontWeight.bold,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '한 주에 30g도 안 써요. 집에 있거나 작은 포장이면 충분해요.',
                            style: TossTextStyle.st11(color: AppColors.sub),
                          ),
                        ),
                        children: [
                          for (final i in minor)
                            _ItemTile(item: i, readOnly: v.offline),
                        ],
                      ),
                    ),
                  ),
                if (w.pantry.isNotEmpty)
                  SectionCard(
                    title: '집에 있는지 확인',
                    padding: const EdgeInsets.fromLTRB(20, 20, 8, 8),
                    child: Column(
                      children: [
                        for (final i in w.pantry)
                          _ItemTile(item: i, readOnly: v.offline, pantry: true),
                      ],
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
    final until = item.carriedUntil;
    // 넘겨받은 재료는 체크가 "집에 있어요"라서 흐리게 하지 않아요.
    final dim = (item.checked && until == null) || item.notNeeded;
    final sub = <String>[
      if (until != null) ...[
        '${until.month}월 ${until.day}일까지',
        item.needG < 1 ? '이번 식단엔 안 써요' : '이번 식단에 ${item.needG.round()}g 써요',
      ] else if (item.notNeeded)
        '이제 필요 없어요'
      else if (!pantry) ...[
        if (item.needText != null)
          '필요 ${item.needText}'
        else
          item.needG < 1 ? '필요 조금 (1g 미만)' : '필요 ${item.needG.round()}g',
        // 달걀처럼 개수로 보여주는 재료는 남는 양도 개수로 (한 개도 안 남으면 안 보여줘요)
        if (item.leftoverText != null)
          '남는 양 ${item.leftoverText}'
        else if (item.needText == null && (item.leftoverG ?? 0) >= 1)
          '남는 양 ${item.leftoverG!.round()}g',
        if (item.keepTip != null && !item.checked) item.keepTip!,
      ],
      if (item.status == 'leftover' && until == null) '산 것 중 남음',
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
      contentPadding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      checkboxShape: const CircleBorder(),
      side: const BorderSide(color: TossColors.grey300, width: 2),
      controlAffinity: ListTileControlAffinity.leading,
      title: Row(
        children: [
          Expanded(
            child: Text(
              item.name,
              style: TossTextStyle.t6(
                color: dim ? TossColors.grey400 : AppColors.title,
                weight: TossFontWeight.medium,
                decoration: dim ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          if (!pantry && !item.notNeeded && until == null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text(
                item.buyText,
                style: TossTextStyle.st10(
                  color: dim ? TossColors.grey400 : AppColors.body,
                  weight: TossFontWeight.semiBold,
                ),
              ),
            ),
        ],
      ),
      subtitle: sub.isEmpty
          ? null
          : Text(
              sub.join(' · '),
              style: TossTextStyle.st12(color: AppColors.hint),
            ),
    );
  }
}
