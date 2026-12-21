import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/time/clock.dart';
import '../../core/ui/blue_header.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/plan_state.dart';
import '../../core/ui/emoji.dart';
import 'dish_emoji.dart';
import 'dish_video.dart';

/// 메뉴 상세(조리 시간, 난이도, 재료). 같은 메뉴는 한 번만 받아요.
final dishDetailProvider = FutureProvider.family<DishDetail, int>(
  (ref, id) => ref.read(repositoryProvider).dish(id),
);

/// 요리 탭에 보여 줄 메뉴 하나: 같은 날 여러 끼니에 나오면 한 줄로 모아요.
class CookItem {
  CookItem({required this.item, required this.meals, required this.done});

  final PlanItem item;
  final List<String> meals;

  /// 이 메뉴가 나오는 끼니를 모두 먹었거나 건너뛰었으면 true
  final bool done;

  int get dishId => item.dishId!;
}

/// 하루 끼니에서 만들 메뉴만 골라요 (직접 입력한 메뉴는 빼요).
List<CookItem> cookItemsOf(PlanDay day) {
  final byDish = <int, (PlanItem, List<String>, bool)>{};
  for (final m in day.meals) {
    final finished = m.state == 'eaten' || m.state == 'skipped';
    for (final i in m.items) {
      final id = i.dishId;
      if (id == null) continue;
      final old = byDish[id];
      if (old == null) {
        byDish[id] = (i, [m.label], finished);
      } else {
        byDish[id] = (old.$1, [...old.$2, m.label], old.$3 && finished);
      }
    }
  }
  return [
    for (final v in byDish.values)
      CookItem(item: v.$1, meals: v.$2, done: v.$3),
  ];
}

/// 미리 만들어 둘 요리: 같은 메뉴가 남은 날에 여러 번 나오면 한 번에 만들어요.
class PrepTask {
  PrepTask({
    required this.item,
    required this.times,
    required this.grams,
    required this.days,
  });

  final PlanItem item;
  final int times;
  final double grams;
  final List<DateTime> days;
}

List<PrepTask> prepTasksOf(Plan plan, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final groups = <int, List<(PlanItem, DateTime)>>{};
  final prepSlots = plan.mealPrep?.slots.toSet();
  for (final d in plan.days) {
    if (d.date.isBefore(today)) continue;
    for (final m in d.meals) {
      if (m.state == 'eaten' || m.state == 'skipped') continue;
      if (prepSlots != null && !prepSlots.contains(m.slotIndex)) continue;
      for (final i in m.items) {
        if (i.dishId == null) continue;
        groups.putIfAbsent(i.dishId!, () => []).add((i, d.date));
      }
    }
  }
  final tasks = [
    for (final g in groups.values)
      if (g.length >= 2)
        PrepTask(
          item: g.first.$1,
          times: g.length,
          grams: g.fold(0.0, (a, e) => a + (e.$1.grams ?? 0)),
          days: [for (final e in g) e.$2],
        ),
  ];
  tasks.sort((a, b) => b.times.compareTo(a.times));
  return tasks;
}

/// 요리 탭: 오늘·내일 만들 요리와 미리 만들어 둘 요리
class CookScreen extends ConsumerStatefulWidget {
  const CookScreen({super.key});

  @override
  ConsumerState<CookScreen> createState() => _CookScreenState();
}

class _CookScreenState extends ConsumerState<CookScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(currentPlanProvider);
    final plan = current.value?.plan;
    return Scaffold(
      backgroundColor: AppColors.page,
      body: Column(
        children: [
          BlueHeader(
            title: '요리',
            children: [
              const SizedBox(height: 8),
              _Segment(
                labels: const ['오늘', '내일', '미리 만들기'],
                selected: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
            ],
          ),
          Expanded(
            child: switch (current) {
              AsyncError(:final error) when plan == null => ErrorView(
                error: error,
                onRetry: () => ref.invalidate(currentPlanProvider),
              ),
              AsyncLoading() when plan == null => const Center(
                child: CircularProgressIndicator(),
              ),
              _ when plan == null => EmptyState(
                art: const Mascot(mood: MascotMood.basic, size: 120),
                title: '아직 식단이 없어요',
                description: '식단을 만들면 오늘 만들 요리를 모아 드려요.',
                action: FilledButton(
                  onPressed: () => context.push('/create'),
                  child: const Text('식단 만들기'),
                ),
              ),
              _ =>
                _tab == 2
                    ? _PrepView(plan: plan)
                    : _DayCook(plan: plan, tomorrow: _tab == 1),
            },
          ),
        ],
      ),
    );
  }
}

/// 파란 머리 위 고르기 버튼 (고른 것은 흰 바탕)
class _Segment extends StatelessWidget {
  const _Segment({
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: headerDeep,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == selected,
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: TossDuration.fast,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == selected ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      labels[i],
                      style: TossTextStyle.st11(
                        color: i == selected ? headerDeep : Colors.white,
                        weight: TossFontWeight.semiBold,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayCook extends ConsumerWidget {
  const _DayCook({required this.plan, required this.tomorrow});

  final Plan plan;
  final bool tomorrow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final target = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(Duration(days: tomorrow ? 1 : 0));
    PlanDay? day;
    for (final d in plan.days) {
      if (d.date.year == target.year &&
          d.date.month == target.month &&
          d.date.day == target.day) {
        day = d;
      }
    }
    final whenKo = tomorrow ? '내일' : '오늘';
    if (day == null) {
      return EmptyState(
        art: const Mascot(mood: MascotMood.basic, size: 110),
        title: '$whenKo은 식단이 없어요',
        description: '새 식단을 만들면 만들 요리를 모아 드려요.',
      );
    }
    final items = cookItemsOf(day);
    final todo = items.where((c) => !c.done).toList();
    final done = items.where((c) => c.done).toList();
    if (items.isEmpty) {
      return EmptyState(
        art: const Mascot(mood: MascotMood.basic, size: 110),
        title: '$whenKo은 만들 요리가 없어요',
      );
    }
    // 가장 먼저 먹을 끼니에서 열량이 가장 큰 메뉴를 "지금 만들 요리"로 보여 줘요.
    CookItem? hero;
    String? heroMeal;
    for (final m in day.meals) {
      if (m.state == 'eaten' || m.state == 'skipped') continue;
      final main = [...m.items.where((i) => i.dishId != null)]
        ..sort((a, b) => b.nutrition.kcal.compareTo(a.nutrition.kcal));
      if (main.isEmpty) continue;
      hero = todo.firstWhere((c) => c.dishId == main.first.dishId);
      heroMeal = m.label;
      break;
    }
    final rest = [
      for (final c in todo)
        if (c != hero) c,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 24),
      children: [
        if (hero != null)
          _HeroCook(
            item: hero,
            title: tomorrow
                ? '내일 먼저 만들 요리 · $heroMeal'
                : '지금 만들 요리 · $heroMeal',
          )
        else
          SectionCard(
            child: Row(
              children: [
                const Mascot(mood: MascotMood.proud, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '$whenKo 요리는 다 끝났어요!',
                    style: TossTextStyle.t5(
                      color: AppColors.title,
                      weight: TossFontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (rest.isNotEmpty)
          SectionCard(
            title: '$whenKo 만들 요리 ${rest.length}개',
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
            child: Column(children: [for (final c in rest) _CookRow(item: c)]),
          ),
        if (done.isNotEmpty)
          SectionCard(
            title: '먹은 요리 ${done.length}개',
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
            child: Column(children: [for (final c in done) _CookRow(item: c)]),
          ),
      ],
    );
  }
}

/// 영상 자리 (메뉴마다 유튜브 영상 1개를 붙이기 전까지는 회색 칸)
class VideoPlaceholder extends StatelessWidget {
  const VideoPlaceholder({super.key, this.radius = 16});

  final double radius;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          color: TossColors.grey200,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.play_circle_outline,
              size: 40,
              color: TossColors.grey500,
            ),
            const SizedBox(height: 6),
            Text(
              '요리 영상은 준비 중이에요',
              style: TossTextStyle.st12(color: AppColors.sub),
            ),
          ],
        ),
      ),
    );
  }
}

/// 메뉴 칩: 조리 시간, 난이도
class CookChips extends ConsumerWidget {
  const CookChips({super.key, required this.dishId, this.extra = const []});

  final int dishId;
  final List<String> extra;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dishDetailProvider(dishId)).value;
    final chips = [
      if (d?.prepMinutes case final m?) '$m분',
      if (d != null) d.effortKo,
      ...extra,
    ];
    if (chips.isEmpty) return const SizedBox(height: 24);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [for (final c in chips) CookChip(c)],
    );
  }
}

class CookChip extends StatelessWidget {
  const CookChip(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TossTextStyle.st12(
          color: TossColors.grey700,
          weight: TossFontWeight.medium,
        ),
      ),
    );
  }
}

void _openDish(BuildContext context, CookItem c) =>
    context.push('/cook/${c.dishId}', extra: c.item);

class _HeroCook extends StatelessWidget {
  const _HeroCook({required this.item, required this.title});

  final CookItem item;
  final String title;

  @override
  Widget build(BuildContext context) {
    final i = item.item;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TossTextStyle.st11(
              color: AppColors.primary,
              weight: TossFontWeight.semiBold,
            ),
          ),
          const SizedBox(height: 12),
          DishVideoBox(dishId: item.dishId),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  i.name,
                  style: TossTextStyle.t4(
                    color: AppColors.title,
                    weight: TossFontWeight.bold,
                  ),
                ),
              ),
              if (i.amountLabel case final a?)
                Text(a, style: TossTextStyle.st11(color: AppColors.sub)),
            ],
          ),
          const SizedBox(height: 10),
          CookChips(dishId: item.dishId),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => _openDish(context, item),
            child: const Text('재료 보고 만들기'),
          ),
        ],
      ),
    );
  }
}

class _CookRow extends StatelessWidget {
  const _CookRow({required this.item});

  final CookItem item;

  @override
  Widget build(BuildContext context) {
    final i = item.item;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openDish(context, item),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.fill,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: AppEmoji(dishEmoji(i.name), size: 36),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i.name,
                    style: TossTextStyle.t6(
                      color: item.done ? AppColors.sub : AppColors.title,
                      weight: TossFontWeight.semiBold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [item.meals.join('·'), ?i.amountText].join(' · '),
                    style: TossTextStyle.st12(color: AppColors.sub),
                  ),
                  const SizedBox(height: 6),
                  CookChips(dishId: item.dishId),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: TossColors.grey400),
          ],
        ),
      ),
    );
  }
}

/// 미리 만들기: 같은 메뉴를 한 번에 만들어 두면 평일이 편해요.
class _PrepView extends ConsumerWidget {
  const _PrepView({required this.plan});

  final Plan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final tasks = prepTasksOf(plan, now);
    if (tasks.isEmpty) {
      return EmptyState(
        art: const Mascot(mood: MascotMood.basic, size: 110),
        title: '미리 만들어 둘 요리가 없어요',
        description: '식단을 만들 때 밀프렙을 고르면 한 번에 만들 요리를 모아 드려요.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 24),
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: AppColors.primaryWeak,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Mascot(mood: MascotMood.cheer, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '같은 요리 ${tasks.length}가지를 한 번에 만들어 두면\n남은 끼니는 데우기만 하면 돼요.',
                  style: TossTextStyle.st11(
                    color: TossColors.blue700,
                    weight: TossFontWeight.semiBold,
                  ),
                ),
              ),
            ],
          ),
        ),
        SectionCard(
          title: '한 번에 만들 요리',
          padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
          child: Column(
            children: [
              for (final t in tasks)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () =>
                      context.push('/cook/${t.item.dishId}', extra: t.item),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${t.item.name} ${t.times}끼분',
                                style: TossTextStyle.t6(
                                  color: AppColors.title,
                                  weight: TossFontWeight.semiBold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if (t.grams > 0) '모두 ${fmt(t.grams)}g',
                                  _daysText(t.days),
                                ].join(' · '),
                                style: TossTextStyle.st12(color: AppColors.sub),
                              ),
                              const SizedBox(height: 6),
                              CookChips(dishId: t.item.dishId!),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: TossColors.grey400,
                        ),
                      ],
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

String _daysText(List<DateTime> days) {
  final unique = <String>{for (final d in days) '${d.month}/${d.day}'};
  return unique.join(', ');
}
