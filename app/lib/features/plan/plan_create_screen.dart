import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/widgets.dart';
import '../settings/settings_screen.dart' show entitlementsProvider;
import 'plan_state.dart';

/// 하루 끼니 수 (밀프렙에서 반복할 끼니를 고를 때 써요)
final _mealsPerDayProvider = FutureProvider.autoDispose<int>(
  (ref) async =>
      (await ref.read(repositoryProvider).getProfile())?.mealsPerDay ?? 3,
);

/// 상태 확인 간격 (명세: 1.5초)
const pollInterval = Duration(milliseconds: 1500);

/// 4. 식단 만드는 중: 요청 메모(선택) → 만들기 → 1.5초마다 상태 확인
class PlanCreateScreen extends ConsumerStatefulWidget {
  const PlanCreateScreen({super.key, this.month = false});

  final bool month;

  @override
  ConsumerState<PlanCreateScreen> createState() => _PlanCreateScreenState();
}

class _PlanCreateScreenState extends ConsumerState<PlanCreateScreen> {
  final _note = TextEditingController();
  late bool _month = widget.month;
  bool _nextMonday = false;
  bool _working = false;
  // 밀프렙: 켜면 고른 끼니를 _batchDays일분씩 같은 메뉴로 반복해요. 기본은 점심, 3일분.
  bool _prep = false;
  Set<int>? _prepSlots;
  int _batchDays = 3;
  // 점심은 도시락: 국물·면 없이 싸 가기 좋은 메뉴만 넣어요.
  bool _lunchbox = false;
  // 쉬운 요리 위주: 튀김·베이킹·김치 담그기처럼 손 많이 가는 메뉴는 빼요. 기본으로 켜요.
  bool _easy = true;
  Timer? _timer;
  int _ticks = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _note.dispose();
    super.dispose();
  }

  DateTime get _start {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (!_nextMonday) return today;
    final add = (DateTime.monday - today.weekday + 7) % 7;
    return today.add(Duration(days: add == 0 ? 7 : add));
  }

  Future<void> _create() async {
    setState(() {
      _working = true;
      _ticks = 0;
    });
    final repo = ref.read(repositoryProvider);
    try {
      final id = await repo.createPlan(
        period: _month ? 'month' : 'week',
        startDate: _start,
        note: (ref.read(entitlementsProvider).value?.aiPlanAvailable ?? true)
            ? _note.text
            : null,
        mealPrep: _prep && (_prepSlots?.isNotEmpty ?? false)
            ? MealPrep(
                slots: (_prepSlots!.toList()..sort()),
                batchDays: _batchDays,
              )
            : null,
        lunchbox: _lunchbox,
        easyCooking: _easy,
      );
      _poll(id);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _working = false);
      _handleError(e);
    }
  }

  void _handleError(ApiException e) {
    switch (e.code) {
      case 'premium_required' || 'limit_reached':
        askUpgrade(context, e.message);
      case 'profile_required':
        showSnack(context, e.message);
        context.push('/goal?edit=1');
      default:
        showError(context, e);
    }
  }

  void _poll(String id) {
    _timer?.cancel();
    _timer = Timer.periodic(pollInterval, (t) async {
      if (!mounted) return t.cancel();
      setState(() => _ticks++);
      try {
        final (plan, _) = await ref.read(repositoryProvider).plan(id);
        if (!mounted) return;
        if (plan.isReady) {
          t.cancel();
          ref.invalidate(entitlementsProvider); // 무료 AI 체험을 썼는지 다시 읽어요
          await ref.read(currentPlanProvider.notifier).select(id);
          if (mounted) context.go('/plan');
        } else if (plan.isFailed) {
          t.cancel();
          setState(() => _working = false);
          showSnack(context, '식단을 만들지 못했어요. 잠시 뒤 다시 시도해 주세요.');
        }
      } on ApiException catch (e) {
        // 잠깐 끊긴 건 다음 확인 때 다시 봐요. 계속 실패하면 멈춰요.
        if (_ticks > 80 && mounted) {
          t.cancel();
          setState(() => _working = false);
          showError(context, e);
        }
      }
    });
  }

  /// 무료는 첫 식단만 AI로 만들어요. 상태를 아직 못 읽었으면 AI로 보고 메모 칸을 보여 줘요.
  /// build 안에서만 불러요 (watch).
  bool get _aiPlan =>
      ref.watch(entitlementsProvider).value?.aiPlanAvailable ?? true;

  /// 하루 끼니에 점심이 있는지 (끼니 수를 읽기 전에는 있다고 봐요). build 안에서만 불러요.
  bool get _hasLunch {
    final n = ref.watch(_mealsPerDayProvider).value ?? 3;
    return (mealSlotLabels[n] ?? mealSlotLabels[3]!).contains('점심');
  }

  String get _progressText {
    final s = _ticks * pollInterval.inMilliseconds ~/ 1000;
    if (s < 3) return '목표와 선호를 확인하고 있어요';
    if (s < 8) return '끼니마다 메뉴를 고르고 있어요';
    if (s < 15) return '탄단지에 맞게 양을 맞추고 있어요';
    return '장보기 목록을 정리하고 있어요';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_working,
      child: Scaffold(
        appBar: AppBar(title: const Text('식단 만들기')),
        body: _working ? _progress() : _form(),
      ),
    );
  }

  Widget _progress() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Mascot(mood: MascotMood.cheer, size: 160),
            const SizedBox(height: 20),
            const SizedBox(
              width: 160,
              child: LinearProgressIndicator(minHeight: 6),
            ),
            const SizedBox(height: 20),
            Text(
              _progressText,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _month ? '한 달 식단은 1분쯤 걸릴 수 있어요.' : '보통 10~30초 걸려요.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  /// 밀프렙 선택: 반복할 끼니와 며칠분씩 만들지
  List<Widget> _prepSection() {
    final loaded = ref.watch(_mealsPerDayProvider).value;
    final labels = mealSlotLabels[loaded ?? 3] ?? mealSlotLabels[3]!;
    final lunch = {labels.contains('점심') ? labels.indexOf('점심') : 0};
    // 끼니 수를 읽기 전에는 기본값만 보여 주고, 읽은 뒤에 선택을 정해요.
    final slots = loaded == null ? lunch : (_prepSlots ??= lunch);
    return [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          '밀프렙으로 만들기',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        subtitle: const Text(
          '고른 끼니를 같은 메뉴·같은 양으로 며칠씩 반복해요. 도시락을 한 번에 준비하기 좋아요.',
        ),
        value: _prep,
        onChanged: (v) => setState(() => _prep = v),
      ),
      if (_prep) ...[
        const SizedBox(height: 4),
        const Text('반복할 끼니'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (var i = 0; i < labels.length; i++)
              FilterChip(
                label: Text(labels[i]),
                selected: slots.contains(i),
                onSelected: (on) => setState(() {
                  if (on) {
                    slots.add(i);
                  } else if (slots.length > 1) {
                    slots.remove(i); // 하나는 남겨요
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        const Text('한 번에 며칠분'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (var n = 2; n <= 7; n++)
              ChoiceChip(
                label: Text('$n일분'),
                selected: _batchDays == n,
                onSelected: (_) => setState(() => _batchDays = n),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '반복 끼니에는 냉동해 두기 좋은 메뉴만 넣어요. '
          '냉동해 두고 먹기 전날 냉장실로 옮겨 녹이고, 녹인 건 다시 얼리지 마세요. '
          '일주일이면 ${(7 / _batchDays).ceil()}번 만들어요.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ];
  }

  Widget _form() {
    final start = _start;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('기간', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('일주일')),
            ButtonSegment(
              value: true,
              label: Text('한 달'),
              icon: Icon(Icons.workspace_premium, size: 18),
            ),
          ],
          selected: {_month},
          onSelectionChanged: (s) => setState(() => _month = s.first),
        ),
        const SizedBox(height: 20),
        Text('시작일', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('오늘부터')),
            ButtonSegment(value: true, label: Text('다음 월요일부터')),
          ],
          selected: {_nextMonday},
          onSelectionChanged: (s) => setState(() => _nextMonday = s.first),
        ),
        const SizedBox(height: 6),
        Text(
          '${start.year}년 ${mdKo(start)} (${weekdayKo(start)}) 시작',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            '만들기 쉬운 요리 위주로',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: const Text('튀김·베이킹·김치 담그기처럼 손이 많이 가는 메뉴는 빼고 짜요.'),
          value: _easy,
          onChanged: (v) => setState(() => _easy = v),
        ),
        if (_hasLunch)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '점심은 도시락으로',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: const Text('국물·면 없이 싸 가기 좋은 메뉴로 점심을 짜요.'),
            value: _lunchbox,
            onChanged: (v) => setState(() => _lunchbox = v),
          ),
        ..._prepSection(),
        const SizedBox(height: 20),
        if (_aiPlan) ...[
          Text('요청 메모 (선택)', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            maxLength: 100,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: '예: 매운 건 빼고, 생선 요리는 자주',
            ),
          ),
          const Text(
            '메모는 AI 추천에 쓰여요. 이름·몸무게 같은 개인정보는 적지 말아 주세요.',
            style: TextStyle(fontSize: 12),
          ),
        ] else
          Card(
            child: ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: const Text('이번 식단은 기본 식단으로 만들어요'),
              subtitle: const Text(
                '무료 AI 식단은 첫 식단에서 써 봤어요. 기본 식단도 목표 열량과 단백질은 똑같이 맞춰요. '
                '프리미엄에서는 AI가 요청 메모까지 읽고 메뉴를 골라요.',
              ),
              onTap: () => context.push('/paywall'),
            ),
          ),
        const SizedBox(height: 24),
        FilledButton(onPressed: _create, child: const Text('식단 만들기')),
      ],
    );
  }
}
