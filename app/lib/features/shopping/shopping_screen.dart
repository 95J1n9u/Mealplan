import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/storage/local_store.dart';
import '../../core/time/clock.dart';
import '../../core/ui/blue_header.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../fridge/fridge_screen.dart';
import '../plan/plan_state.dart';
import 'share_text.dart';

/// 다음 식단을 미리 만들었을 때 장보기에서 지금 보는 식단. null이면 새로 만든(다음) 식단.
class ShoppingPlan extends Notifier<String?> {
  @override
  String? build() => null;

  void show(String? planId) => state = planId;
}

final shoppingPlanProvider = NotifierProvider<ShoppingPlan, String?>(
  ShoppingPlan.new,
);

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
    final picked = ref.watch(shoppingPlanProvider);
    final id =
        plan.plan.openEarlierPlanIds(ref.read(clockProvider)()).contains(picked)
        ? picked!
        : plan.plan.id;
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

/// 9. 장보기 목록: 파란 머리(남은 개수, 진행 막대, 세 칸) + 진열대 칩 + 진열대별 카드.
/// 담은 것은 그 자리에서 회색·줄 긋기로 바뀌고 아래로 옮기지 않아요 (2026-12-21 사용자 요청).
class ShoppingScreen extends ConsumerStatefulWidget {
  const ShoppingScreen({super.key});

  @override
  ConsumerState<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends ConsumerState<ShoppingScreen> {
  int _week = 0;

  /// 고른 진열대 (null이면 전체)
  String? _aisle;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(shoppingProvider);
    return Scaffold(
      backgroundColor: AppColors.page,
      body: switch (s) {
        AsyncData(value: final v?) when v.list.weeks.isNotEmpty => _body(v),
        AsyncData(value: final v?) => Column(
          children: [
            if (v.offline) const OfflineBanner(),
            const BlueHeader(title: '냉장고·장보기', children: [KitchenSwitch()]),
            const Expanded(
              child: EmptyState(
                art: Mascot(mood: MascotMood.basic, size: 110),
                title: '장보기 목록이 비어 있어요',
              ),
            ),
          ],
        ),
        AsyncData() => Column(
          children: [
            const BlueHeader(title: '냉장고·장보기', children: [KitchenSwitch()]),
            Expanded(
              child: EmptyState(
                art: const Mascot(mood: MascotMood.basic, size: 110),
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
            ),
          ],
        ),
        AsyncError(:final error) => Column(
          children: [
            const BlueHeader(title: '냉장고·장보기', children: [KitchenSwitch()]),
            Expanded(
              child: ErrorView(
                error: error,
                onRetry: () => ref.invalidate(shoppingProvider),
              ),
            ),
          ],
        ),
        _ => const Column(
          children: [
            BlueHeader(title: '냉장고·장보기', children: [KitchenSwitch()]),
            Expanded(child: Center(child: CircularProgressIndicator())),
          ],
        ),
      },
    );
  }

  /// 이 주에 해당하는 식단 날짜 ("12월 18일 ~ 20일 식단")
  String? _periodText(String planId, int weekIndex) {
    final plan = ref.watch(currentPlanProvider).value?.plan;
    final days = [
      for (final d in plan?.days ?? const <PlanDay>[])
        if ((d.planId ?? plan!.id) == planId) d,
    ];
    if (days.isEmpty) return null;
    final from = (weekIndex * 7).clamp(0, days.length - 1);
    final to = (from + 6).clamp(0, days.length - 1);
    final a = days[from].date;
    final b = days[to].date;
    if (from == to) return '${a.month}월 ${a.day}일 식단';
    final end = a.month == b.month ? '${b.day}일' : '${b.month}월 ${b.day}일';
    return '${a.month}월 ${a.day}일 ~ $end 식단';
  }

  Widget _body(ShoppingView v) {
    final weeks = v.list.weeks;
    final w = weeks[_week.clamp(0, weeks.length - 1)];
    final current = ref.watch(currentPlanProvider).value?.plan;
    final earlier =
        current?.openEarlierPlanIds(ref.watch(clockProvider)()) ??
        const <String>[];
    // 지난 식단에서 남은 재료는 따로 모아요. 살 것이 아니라 개수에서 빼요.
    final carried = [
      for (final a in w.aisles)
        for (final i in a.items)
          if (i.carried) i,
    ];
    // 이제 필요 없는 줄과 조금만 쓰는 재료는 개수에서 빼요.
    bool counted(ShoppingItem i) => !i.notNeeded && !i.minor && !i.carried;
    final all = [
      for (final a in w.aisles)
        for (final i in a.items)
          if (counted(i)) i,
    ];
    final done = all.where((i) => i.checked).length;
    final left = all.length - done;
    final finished = all.isNotEmpty && left == 0;
    // 진열대 카드에는 담은 줄도 그 자리에 둬요 (회색·줄 긋기)
    List<ShoppingItem> open(AisleGroup a) => [
      for (final i in a.items)
        if (!i.carried) i,
    ];
    final aisles = [
      for (final a in w.aisles)
        if (open(a).isNotEmpty) a,
    ];
    final aisle = aisles.any((a) => a.code == _aisle) ? _aisle : null;
    final period = _periodText(v.list.planId, w.weekIndex);
    // 파란 머리도 목록과 같이 올라가서 아래 줄이 더 많이 보여요.
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(shoppingProvider),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          BlueHeader(
            title: '냉장고·장보기',
            actions: [
              HeaderChip(
                '목록 보내기',
                icon: Icons.ios_share,
                onTap: () => SharePlus.instance.share(
                  ShareParams(text: shoppingShareText(w)),
                ),
              ),
            ],
            children: [
              KitchenSwitch(shoppingBadge: left),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (period != null)
                          Text(
                            period,
                            style: TossTextStyle.st11(color: Colors.white70),
                          ),
                        const SizedBox(height: 2),
                        Text(
                          finished ? '장보기 끝!' : '$left개 남았어요',
                          style: TossTextStyle.t2(
                            color: Colors.white,
                            weight: TossFontWeight.bold,
                          ),
                        ),
                        if (w.cost case final c?) ...[
                          const SizedBox(height: 2),
                          Text(
                            wrapByWords('다 사면 ${c.label}'),
                            style: TossTextStyle.st11(color: Colors.white),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Mascot(
                    mood: finished ? MascotMood.proud : MascotMood.cheer,
                    size: 60,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: all.isEmpty ? 0 : done / all.length,
                        minHeight: 8,
                        color: Colors.white,
                        backgroundColor: headerDeep,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '$done / ${all.length} 담음',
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
                    label: '담을 것',
                    value: '$left개',
                    sub: left == 0 ? '다 담았어요' : '마트에서 살 것',
                  ),
                  HeaderTile(
                    label: '집에 확인',
                    value: '${w.pantry.length}개',
                    sub: '있으면 안 사요',
                  ),
                  HeaderTile(
                    label: '남은 재료',
                    value: '${carried.length}개',
                    sub: '지난 식단에서',
                  ),
                ],
              ),
              // 다음 식단을 미리 만들었으면 두 식단의 장보기를 오가요.
              if (earlier.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final (text, id) in [
                      ('지금 식단', earlier.last),
                      ('다음 식단', null),
                    ])
                      _Pill(
                        text: text,
                        selected: (id ?? current!.id) == v.list.planId,
                        onBlue: true,
                        onTap: () {
                          setState(() {
                            _week = 0;
                            _aisle = null;
                          });
                          ref.read(shoppingPlanProvider.notifier).show(id);
                        },
                      ),
                  ],
                ),
              ],
              if (weeks.length > 1) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < weeks.length; i++)
                      _Pill(
                        text: '${weeks[i].weekIndex + 1}주차',
                        selected: i == _week,
                        onBlue: true,
                        onTap: () => setState(() {
                          _week = i;
                          _aisle = null;
                        }),
                      ),
                  ],
                ),
              ],
            ],
          ),
          if (v.offline) const OfflineBanner(),
          if (aisles.length > 1)
            SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                children: [
                  _Pill(
                    text: '전체 ${aisles.fold(0, (n, a) => n + open(a).length)}',
                    selected: aisle == null,
                    onTap: () => setState(() => _aisle = null),
                  ),
                  for (final a in aisles)
                    _Pill(
                      text: '${a.name} ${open(a).length}',
                      selected: aisle == a.code,
                      onTap: () => setState(() => _aisle = a.code),
                    ),
                ],
              ),
            )
          else
            const SizedBox(height: 12),
          if (aisle == null && carried.isNotEmpty)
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
          for (final a in aisles)
            if (aisle == null || a.code == aisle)
              SectionCard(
                title: a.name,
                trailing: open(a).where(counted).isEmpty
                    ? null
                    : Text(
                        switch (open(a)
                            .where((i) => counted(i) && !i.checked)
                            .length) {
                          0 => '다 담았어요',
                          final n => '$n개 남음',
                        },
                        style: TossTextStyle.st11(
                          color: AppColors.primary,
                          weight: TossFontWeight.semiBold,
                        ),
                      ),
                padding: const EdgeInsets.fromLTRB(20, 20, 8, 8),
                child: Column(
                  children: [
                    for (final i in open(a))
                      _ItemTile(item: i, readOnly: v.offline),
                  ],
                ),
              ),
          if (aisle == null && w.pantry.isNotEmpty)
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
    );
  }
}

/// 진열대·주차 고르기 칩 (고른 것은 진한 회색, 파란 머리 위에서는 흰색)
class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.selected,
    required this.onTap,
    this.onBlue = false,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;
  final bool onBlue;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = onBlue
        ? (
            selected ? Colors.white : headerDeep,
            selected ? headerDeep : Colors.white,
          )
        : (
            selected ? AppColors.title : AppColors.surface,
            selected ? Colors.white : TossColors.grey700,
          );
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              text,
              style: TossTextStyle.st11(
                color: fg,
                weight: TossFontWeight.semiBold,
              ),
            ),
          ),
        ),
      ),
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
        if (item.priceWon case final won?) '약 ${wonText(won)}',
        if (item.keepTip != null && !item.checked) item.keepTip!,
      ],
      if (item.status == 'leftover' && until == null) '산 것 중 남음',
    ];
    final showChip = item.minor && !item.checked && until == null;
    final showBuy = !pantry && !item.notNeeded && until == null;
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
      // 살 양 글이 길어도(예: "즉석밥 8개 (6개입 + 낱개 2)") 오른쪽에서 줄을 바꿔요.
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
          if (showChip || showBuy) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (showChip)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: TossColors.orange50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '집에 있나요?',
                            style: TossTextStyle.st12(
                              color: TossColors.orange700,
                              weight: TossFontWeight.semiBold,
                            ),
                          ),
                        ),
                      if (showBuy)
                        Text(
                          item.buyText,
                          textAlign: TextAlign.right,
                          style: TossTextStyle.st10(
                            color: dim ? TossColors.grey400 : AppColors.body,
                            weight: TossFontWeight.semiBold,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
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
