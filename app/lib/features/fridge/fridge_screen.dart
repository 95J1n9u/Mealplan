import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/blue_header.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/plan_state.dart';
import '../shopping/shopping_screen.dart';

/// 냉장고·장보기 탭에서 지금 보는 쪽: true면 냉장고
class KitchenSide extends Notifier<bool> {
  @override
  bool build() => false;

  void show(bool fridge) => state = fridge;
}

final kitchenFridgeProvider = NotifierProvider<KitchenSide, bool>(
  KitchenSide.new,
);

/// 아래 탭 "냉장고·장보기": 위 스위치로 냉장고와 장보기를 오가요
class KitchenScreen extends ConsumerWidget {
  const KitchenScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(kitchenFridgeProvider)
      ? const FridgeScreen()
      : const ShoppingScreen();
}

/// 파란 머리 안 [냉장고 | 장보기] 스위치
class KitchenSwitch extends ConsumerWidget {
  const KitchenSwitch({super.key, this.shoppingBadge});

  final int? shoppingBadge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fridge = ref.watch(kitchenFridgeProvider);
    Widget tab(String text, bool on, bool value) => Expanded(
      child: Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => ref.read(kitchenFridgeProvider.notifier).show(value),
            child: SizedBox(
              height: 40,
              child: Center(
                child: Text(
                  text,
                  style: TossTextStyle.t6(
                    color: on ? AppColors.primary : Colors.white,
                    weight: TossFontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final badge = shoppingBadge;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: headerDeep,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          tab('냉장고', fridge, true),
          tab(
            badge != null && badge > 0 ? '장보기 $badge' : '장보기',
            !fridge,
            false,
          ),
        ],
      ),
    );
  }
}

final fridgeProvider = FutureProvider.autoDispose<List<FridgeItem>?>((
  ref,
) async {
  final plan = ref.watch(currentPlanProvider).value?.plan;
  if (plan == null || !plan.isReady) return null;
  return ref.read(repositoryProvider).fridge(plan.id);
});

/// 냉장고 (짐작): 산 재료와 먹은 끼니로 짐작한 목록. 양은 보여 주지 않아요.
class FridgeScreen extends ConsumerStatefulWidget {
  const FridgeScreen({super.key});

  @override
  ConsumerState<FridgeScreen> createState() => _FridgeScreenState();
}

class _FridgeScreenState extends ConsumerState<FridgeScreen> {
  // 방금 "다 썼어요"를 누른 재료 (다시 누르면 되돌려요)
  final Set<int> _gone = {};

  Future<void> _toggle(String planId, FridgeItem f) async {
    final gone = !_gone.contains(f.foodId);
    setState(() => gone ? _gone.add(f.foodId) : _gone.remove(f.foodId));
    try {
      await ref.read(repositoryProvider).markFridge(planId, f.foodId, gone);
    } catch (e) {
      if (!mounted) return;
      setState(() => gone ? _gone.remove(f.foodId) : _gone.add(f.foodId));
      showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(currentPlanProvider).value?.plan;
    final items = ref.watch(fridgeProvider);
    final header = BlueHeader(
      title: '냉장고·장보기',
      children: const [KitchenSwitch()],
    );
    return Scaffold(
      backgroundColor: AppColors.page,
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(fridgeProvider),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            header,
            const SizedBox(height: 12),
            switch (items) {
              AsyncData(value: final list?) when list.isNotEmpty => _list(
                plan!.id,
                list,
              ),
              AsyncData(value: final list?) when list.isEmpty => const Padding(
                padding: EdgeInsets.only(top: 40),
                child: EmptyState(
                  art: Mascot(mood: MascotMood.basic, size: 100),
                  title: '냉장고가 비어 있어요',
                  description: '장보기에서 산 재료를 체크하면 여기에 생겨요.',
                ),
              ),
              AsyncData() => Padding(
                padding: const EdgeInsets.only(top: 40),
                child: EmptyState(
                  art: const Mascot(mood: MascotMood.basic, size: 100),
                  title: '아직 식단이 없어요',
                  action: SizedBox(
                    width: 200,
                    child: FilledButton(
                      onPressed: () => context.push('/create'),
                      child: const Text('식단 만들기'),
                    ),
                  ),
                ),
              ),
              AsyncError(:final error) => ErrorView(
                error: error,
                onRetry: () => ref.invalidate(fridgeProvider),
              ),
              _ => const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              ),
            },
            const _PantryLink(),
          ],
        ),
      ),
    );
  }

  Widget _list(String planId, List<FridgeItem> list) {
    final first = [
      for (final f in list)
        if (f.useFirst) f.name,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            wrapByWords('산 재료와 먹은 끼니로 짐작한 목록이에요. 다르면 눌러서 고쳐 주세요.'),
            style: TossTextStyle.st11(color: AppColors.sub),
          ),
        ),
        if (first.isNotEmpty)
          SectionCard(
            child: Text(
              wrapByWords(
                '${first.take(2).join(', ')}${first.length > 2 ? ' 등' : ''}은 먼저 쓰는 게 좋아요. '
                '포장 날짜도 확인해 주세요.',
              ),
              style: TossTextStyle.st11(
                color: AppColors.title,
                weight: TossFontWeight.semiBold,
              ),
            ),
          ),
        SectionCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              for (final f in list)
                _FridgeRow(
                  item: f,
                  gone: _gone.contains(f.foodId),
                  onToggle: () => _toggle(planId, f),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FridgeRow extends StatelessWidget {
  const _FridgeRow({
    required this.item,
    required this.gone,
    required this.onToggle,
  });

  final FridgeItem item;
  final bool gone;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final sub = [
      if (item.useFirst) '먼저 쓰기',
      item.plenty ? '넉넉히 있을 거예요' : '조금 남았을 거예요',
      if (item.freezable && item.useFirst) '냉동해 두면 더 오래 둬요',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style:
                      TossTextStyle.t6(
                        color: gone ? AppColors.hint : AppColors.title,
                        weight: TossFontWeight.semiBold,
                      ).copyWith(
                        decoration: gone ? TextDecoration.lineThrough : null,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  gone ? '다 썼어요 · 잘못 눌렀으면 다시 누르세요' : sub,
                  style: TossTextStyle.st12(
                    color: item.useFirst && !gone
                        ? TossColors.orange600
                        : AppColors.sub,
                  ),
                ),
              ],
            ),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: onToggle,
            child: Text(gone ? '되돌리기' : '다 썼어요'),
          ),
        ],
      ),
    );
  }
}

/// 집에 있는 기본 재료 (장보기에서 빼요) → 바꾸기 화면
class _PantryLink extends StatelessWidget {
  const _PantryLink();

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: InkWell(
        onTap: () => context.push('/pantry'),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '집에 있는 기본 재료',
                    style: TossTextStyle.t6(
                      color: AppColors.title,
                      weight: TossFontWeight.semiBold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '쌀·간장 같은 재료는 장보기에서 빼요',
                    style: TossTextStyle.st12(color: AppColors.sub),
                  ),
                ],
              ),
            ),
            Text(
              '바꾸기',
              style: TossTextStyle.st11(
                color: AppColors.primary,
                weight: TossFontWeight.semiBold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
