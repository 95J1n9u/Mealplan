import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/time/clock.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/plan_state.dart';
import 'roulette_wheel.dart';

/// 외식 메뉴 (서버가 내 알레르기·싫어하는 재료가 든 메뉴는 빼고 줘요)
final eatOutProvider = FutureProvider.autoDispose<List<EatOutMenu>>(
  (ref) => ref.watch(repositoryProvider).eatOutMenus(),
);

/// 테스트에서 늘 같은 메뉴가 나오게 바꿔 끼워요
final rouletteRandomProvider = Provider<math.Random>((ref) => math.Random());

const _all = '전체';
const _light = '가볍게';
const _protein = '단백질 든든';

/// 고른 종류의 메뉴만. 가볍게는 600kcal까지, 단백질 든든은 한 그릇에 30g부터예요.
List<EatOutMenu> rouletteMenus(List<EatOutMenu> all, String kind) => [
  for (final m in all)
    if (switch (kind) {
      _all => true,
      _light => m.perServing.kcal <= 600,
      _protein => m.perServing.proteinG >= 30,
      _ => m.category == kind,
    })
      m,
];

/// 돌림판 칸 수
const _slots = 8;

/// 외식 메뉴 룰렛: 밖에서 뭐 먹을지 못 정할 때 돌려요. 나온 메뉴는 오늘 끼니에 바로 적을 수 있어요.
class RouletteScreen extends ConsumerStatefulWidget {
  const RouletteScreen({super.key});

  @override
  ConsumerState<RouletteScreen> createState() => _RouletteScreenState();
}

class _RouletteScreenState extends ConsumerState<RouletteScreen>
    with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );
  String _kind = _all;
  List<EatOutMenu> _wheel = const [];
  double _from = 0;
  double _to = 0;
  EatOutMenu? _picked;

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  /// 돌림판에 올릴 메뉴를 새로 뽑아요
  List<EatOutMenu> _deal(List<EatOutMenu> menus) => ([
    ...menus,
  ]..shuffle(ref.read(rouletteRandomProvider))).take(_slots).toList();

  void _choose(String kind, List<EatOutMenu> all) => setState(() {
    _kind = kind;
    _picked = null;
    _from = _to = 0;
    _wheel = _deal(rouletteMenus(all, kind));
  });

  Future<void> _start(List<EatOutMenu> all) async {
    // 다시 돌릴 때는 새 메뉴로 채워요 (같은 여덟 가지만 돌지 않게)
    final wheel = _picked == null ? _wheel : _deal(rouletteMenus(all, _kind));
    final i = ref.read(rouletteRandomProvider).nextInt(wheel.length);
    setState(() {
      _wheel = wheel;
      _picked = null;
      _from = _to % 1;
      _to = 5 + stopTurn(i, wheel.length);
    });
    // 움직임을 줄여 달라고 한 휴대폰에서는 바로 보여 줘요
    if (MediaQuery.disableAnimationsOf(context)) {
      _spin.value = 1;
    } else {
      await _spin.forward(from: 0);
    }
    if (mounted) setState(() => _picked = wheel[i]);
  }

  /// 나온 메뉴를 오늘 끼니에 적으러 가요 (저장은 "실제로 먹은 것" 화면에서)
  Future<void> _record(List<Meal> open) async {
    final menu = _picked!;
    final meal = open.length == 1
        ? open.first
        : await showModalBottomSheet<Meal>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text(
                      '어느 끼니에 먹나요?',
                      style: TossTextStyle.t4(
                        color: AppColors.title,
                        weight: TossFontWeight.bold,
                      ),
                    ),
                  ),
                  for (final m in open)
                    ListTile(
                      title: Text(m.label),
                      onTap: () => Navigator.pop(ctx, m),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
    if (meal == null || !mounted) return;
    context.pushReplacement(
      '/meal/${meal.id}/edit?out=1',
      extra: menu.toOption(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final menus = ref.watch(eatOutProvider);
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('외식 메뉴 룰렛'),
      ),
      body: switch (menus) {
        AsyncData(:final value) => _body(value),
        AsyncError(:final error) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(eatOutProvider),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _body(List<EatOutMenu> all) {
    if (_wheel.isEmpty && rouletteMenus(all, _kind).isNotEmpty) {
      _wheel = _deal(rouletteMenus(all, _kind));
    }
    final now = ref.watch(clockProvider)();
    final view = ref.watch(currentPlanProvider).value;
    // 오늘 아직 안 적은 끼니
    final open = [
      if (view != null && !view.offline)
        for (final d in view.plan.days)
          if (DateUtils.isSameDay(d.date, now))
            for (final m in d.meals)
              if (m.state == 'planned' ||
                  m.state == 'locked' ||
                  (m.state == 'log' && m.items.isEmpty))
                m,
    ];
    final spinning = _spin.isAnimating;
    final picked = _picked;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              // 나온 메뉴는 작은 화면에서도 바로 보이게 돌림판 위에 적어요
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 84),
                child: picked == null
                    ? const PageTitle(
                        '오늘 밖에서 뭐 먹지?',
                        description: '고르기 어려울 때 돌려 보세요.',
                        padding: EdgeInsets.fromLTRB(20, 4, 20, 12),
                      )
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                '${picked.name} 어때요?',
                                style: TossTextStyle.t3(
                                  color: AppColors.title,
                                  weight: TossFontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            MacroLine(picked.perServing),
                          ],
                        ),
                      ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  spacing: 6,
                  children: [
                    for (final k in [
                      _all,
                      _light,
                      _protein,
                      ...{for (final m in all) m.category},
                    ])
                      ChoiceChip(
                        label: Text(k),
                        showCheckmark: false,
                        backgroundColor: AppColors.surface,
                        selected: _kind == k,
                        onSelected: spinning ? null : (_) => _choose(k, all),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              if (_wheel.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text(
                    wrapByWords('이 종류에는 알레르기와 싫어하는 재료를 빼고 남은 메뉴가 없어요.'),
                    textAlign: TextAlign.center,
                    style: TossTextStyle.t6(color: AppColors.sub),
                  ),
                )
              else ...[
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: ExcludeSemantics(
                      child: AnimatedBuilder(
                        animation: _spin,
                        builder: (_, _) => RouletteWheel(
                          names: [for (final m in _wheel) m.name],
                          turns:
                              _from +
                              (_to - _from) *
                                  Curves.easeOutCubic.transform(_spin.value),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  wrapByWords(
                    '열량은 식당 1인분 어림값이에요. 알레르기와 싫어하는 재료가 흔히 드는 메뉴는 뺐지만 가게마다 재료가 달라요. 알레르기가 있으면 가게에 꼭 물어보세요.',
                  ),
                  textAlign: TextAlign.center,
                  style: TossTextStyle.st12(color: AppColors.hint),
                ),
              ),
            ],
          ),
        ),
        BottomCta(
          child: Row(
            children: [
              if (picked != null && open.isNotEmpty) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _start(all),
                    child: const Text('다시 돌리기'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _record(open),
                    child: const Text('이걸로 먹기'),
                  ),
                ),
              ] else
                Expanded(
                  child: FilledButton(
                    onPressed: spinning || _wheel.isEmpty
                        ? null
                        : () => _start(all),
                    child: Text(
                      spinning
                          ? '고르는 중…'
                          : picked == null
                          ? '돌리기'
                          : '다시 돌리기',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
