import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/ads/rewarded_ads.dart';
import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/storage/local_store.dart';
import '../../core/time/clock.dart';
import '../../core/ui/did_you_know.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/emoji.dart';
import '../../core/ui/widgets.dart';
import '../settings/settings_screen.dart' show entitlementsProvider;
import 'plan_state.dart';

/// 만들기를 이만큼 기다려도 안 끝나면 화면을 돌려줘요 (서버는 2분이면 멈춘 식단을 실패로 끝내요)
const maxWaitTicks = 160; // 1.5초 × 160 = 4분

/// 하루 끼니 수 (밀프렙에서 반복할 끼니를 고를 때 써요)
final _mealsPerDayProvider = FutureProvider.autoDispose<int>(
  (ref) async =>
      (await ref.read(repositoryProvider).getProfile())?.mealsPerDay ?? 3,
);

/// 상태 확인 간격 (명세: 1.5초)
const pollInterval = Duration(milliseconds: 1500);
// 광고 시청 확인을 기다릴 때 다시 보내는 간격
const adRetryDelay = Duration(seconds: 1);

/// 4. 식단 만드는 중: 요청 메모(선택) → 만들기 → 1.5초마다 상태 확인
/// 첫날 고르는 주재료 칩 (우리 메뉴에 많이 쓰는 순). 못 받으면 칸을 숨겨요.
final _mainIngredientsProvider = FutureProvider.autoDispose<List<String>>((
  ref,
) async {
  try {
    return await ref.read(repositoryProvider).mainIngredients();
  } catch (_) {
    return const [];
  }
});

class PlanCreateScreen extends ConsumerStatefulWidget {
  const PlanCreateScreen({super.key, this.quick = false});

  /// 바로 만들기: 지난번 설정(끼니 방식·도시락·쉬운 요리)으로 지금 식단 다음 날부터
  /// 이어서 바로 만들어요. 식단 끝 카드와 알림에서 한 번 눌러 오는 길이에요.
  final bool quick;

  @override
  ConsumerState<PlanCreateScreen> createState() => _PlanCreateScreenState();
}

class _PlanCreateScreenState extends ConsumerState<PlanCreateScreen> {
  final _note = TextEditingController();
  // 시작일: today(오늘), next(지금 식단 다음 날, 이어서), monday(다음 월요일). null이면 알아서 골라요.
  String? _startKind;
  bool _working = false;
  // 밀프렙: 켜면 고른 끼니를 _batchDays일분씩 같은 메뉴로 반복해요. 기본은 점심, 3일분.
  bool _prep = false;
  Set<int>? _prepSlots;
  int _batchDays = 3;
  // 점심은 도시락: 국물·면 없이 싸 가기 좋은 메뉴만 넣어요.
  late bool _lunchbox = ref.read(localStoreProvider).getBool(Keys.lunchbox);
  // 끼니 이름 → plan / log / skip. 아침은 기본 "먹고 기록"이에요.
  late final Map<String, String> _modes = {
    for (final e
        in (ref.read(localStoreProvider).getJson(Keys.mealModes) ?? {}).entries)
      e.key: e.value as String,
  };
  // 첫날: 냉장고에 있는 주재료 (이걸 먼저 쓰게 짜요)
  final Set<String> _have = {};
  // 쉬운 요리 위주: 튀김·베이킹·김치 담그기처럼 손 많이 가는 메뉴는 빼요. 기본으로 켜요.
  late bool _easy = !ref.read(localStoreProvider).getBool(Keys.easyCookingOff);
  Timer? _timer;
  int _ticks = 0;
  bool _checking = false;

  /// 만드는 동안 6초마다 바꿔 보여 줄 상식
  final _tips = shuffledDidYouKnow();

  @override
  void initState() {
    super.initState();
    if (widget.quick) {
      _working = true; // 설정 화면을 잠깐도 보여 주지 않고 바로 만드는 중으로
      WidgetsBinding.instance.addPostFrameCallback((_) => _create());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _note.dispose();
    super.dispose();
  }

  // 3일 식단만 만들어요 (2026-12-23 결정). 7일 식단은 없앴어요.
  bool get _isWeek => false;

  int get _days => _isWeek ? 7 : 3;

  DateTime get _today {
    // 다른 화면처럼 앱 시계를 따라요 (테스트에서 날짜를 고정할 수 있게)
    final now = ref.read(clockProvider)();
    return DateTime(now.year, now.month, now.day);
  }

  /// 지금 식단이 내일 이후까지 이어지면, 그 다음 날부터 이어서 만들 수 있어요.
  DateTime? get _nextStart {
    final plan = ref.read(currentPlanProvider).value?.plan;
    if (plan == null || plan.days.isEmpty) return null;
    final last = plan.days.last.date;
    final end = DateTime(last.year, last.month, last.day + 1);
    return end.isAfter(_today) ? end : null;
  }

  String get _kind {
    final k = _startKind;
    if (k == 'next' && _nextStart != null) return k!;
    if (k == 'monday' && _isWeek) return k!;
    if (k == 'today') return k!;
    return _nextStart != null ? 'next' : 'today';
  }

  DateTime get _start {
    switch (_kind) {
      case 'next':
        return _nextStart!;
      case 'monday':
        final add = (DateTime.monday - _today.weekday + 7) % 7;
        return _today.add(Duration(days: add == 0 ? 7 : add));
      default:
        return _today;
    }
  }

  Future<void> _create() async {
    setState(() {
      _working = true;
      _ticks = 0;
    });
    final repo = ref.read(repositoryProvider);
    // 바로 만들기는 설정 화면을 안 거쳐서 아직 안 읽은 값이 있어요. 만드는 동안 붙들어 둬요.
    final entSub = ref.listenManual(entitlementsProvider, (_, _) {});
    final mealsSub = ref.listenManual(_mealsPerDayProvider, (_, _) {});
    try {
      // 끼니 수를 모르면 "먹고 기록" 끼니 번호가 밀려서(하루 2끼면 점심이 아침 자리) 꼭 먼저 읽어요.
      await ref.read(_mealsPerDayProvider.future);
      Entitlements? ent;
      try {
        ent = await ref.read(entitlementsProvider.future);
      } on ApiException {
        // 광고가 필요한지 모르면 그대로 보내요. 필요하면 서버가 알려 줘요.
      }
      if (!mounted) return;
      String? adToken;
      if (ent?.adRequired ?? false) {
        adToken = await _watchAd(repo);
        if (adToken == null) return;
      }
      final id = await _createWithAd(
        repo,
        adToken,
        period: _isWeek ? 'week' : 'days3',
        startDate: _start,
        note: (ent?.aiPlanAvailable ?? true) ? _note.text : null,
        mealPrep: _prep && (_prepSlots?.isNotEmpty ?? false)
            ? MealPrep(
                slots: (_prepSlots!.toList()..sort()),
                batchDays: _batchDays.clamp(2, _days),
              )
            : null,
        lunchbox: _lunchbox,
        easyCooking: _easy,
      );
      _poll(id);
      final store = ref.read(localStoreProvider);
      unawaited(store.setBool(Keys.lunchbox, _lunchbox));
      unawaited(store.setBool(Keys.easyCookingOff, !_easy));
      unawaited(store.setJson(Keys.mealModes, _modes));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _working = false);
      _handleError(e);
    } finally {
      entSub.close();
      mealsSub.close();
    }
  }

  /// 무료: 보상형 광고를 끝까지 보면 서버가 준 표를 돌려줘요. 못 봤으면 null (화면을 되돌려요).
  Future<String?> _watchAd(Repository repo) async {
    final token = await repo.rewardToken();
    String? message;
    try {
      if (await ref.read(rewardedAdsProvider).show(customData: token)) {
        return token;
      }
      message = '광고를 끝까지 보면 식단을 만들 수 있어요';
    } on AdUnavailable {
      message = '광고를 불러오지 못했어요. 잠시 뒤 다시 해 주세요';
    }
    if (mounted) {
      setState(() => _working = false);
      showSnack(context, message);
    }
    return null;
  }

  /// 광고 시청 확인(AdMob → 서버)이 조금 늦게 올 수 있어서, ad_pending이면 잠시 뒤 다시 보내요.
  Future<String> _createWithAd(
    Repository repo,
    String? adToken, {
    required String period,
    required DateTime startDate,
    String? note,
    MealPrep? mealPrep,
    required bool lunchbox,
    required bool easyCooking,
  }) async {
    for (var tries = 0; ; tries++) {
      try {
        return await repo.createPlan(
          period: period,
          startDate: startDate,
          note: note,
          mealPrep: mealPrep,
          lunchbox: lunchbox,
          easyCooking: easyCooking,
          adToken: adToken,
          logSlots: [
            for (final (i, l) in _labels.indexed)
              if (_modeOf(l) != 'plan') i,
          ],
          skipSlots: [
            for (final (i, l) in _labels.indexed)
              if (_modeOf(l) == 'skip') i,
          ],
          haveItems: _have.toList(),
        );
      } on ApiException catch (e) {
        if (e.code != 'ad_pending' || tries >= 10) rethrow;
        await Future<void>.delayed(adRetryDelay);
      }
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
      if (_ticks > maxWaitTicks) {
        t.cancel();
        setState(() => _working = false);
        showSnack(context, '식단이 아직 안 끝났어요. 잠시 뒤 설정의 "지난 식단"에서 확인해 주세요.');
        return;
      }
      // 앞 확인이 아직 안 끝났으면(서버가 느릴 때) 겹쳐 묻지 않아요.
      if (_checking) return;
      _checking = true;
      try {
        final (plan, _) = await ref.read(repositoryProvider).plan(id);
        if (!mounted || !t.isActive) return;
        if (plan.isReady) {
          t.cancel();
          ref.invalidate(entitlementsProvider); // 무료 AI 체험을 썼는지 다시 읽어요
          final joined = await ref
              .read(currentPlanProvider.notifier)
              .selectNew(id);
          if (!mounted) return;
          if (joined) {
            showSnack(
              context,
              '${mdKo(plan.startDate)}부터 먹을 식단을 이어 붙였어요. 위 날짜를 눌러 보세요.',
            );
          }
          context.go('/plan');
        } else if (plan.isFailed) {
          t.cancel();
          setState(() => _working = false);
          showSnack(context, '식단을 만들지 못했어요. 한 번 더 만들어 주세요.');
        }
      } on ApiException catch (e) {
        // 잠깐 끊긴 건 다음 확인 때 다시 봐요. 계속 실패하면 멈춰요.
        if (_ticks > 80 && mounted) {
          t.cancel();
          setState(() => _working = false);
          showError(context, e);
        }
      } finally {
        _checking = false;
      }
    });
  }

  /// 무료는 첫 식단만 AI로 만들어요. 상태를 아직 못 읽었으면 AI로 보고 메모 칸을 보여 줘요.
  /// build 안에서만 불러요 (watch).
  bool get _aiPlan =>
      ref.watch(entitlementsProvider).value?.aiPlanAvailable ?? true;

  List<String> get _labels {
    final n = ref.read(_mealsPerDayProvider).value ?? 3;
    return mealSlotLabels[n] ?? mealSlotLabels[3]!;
  }

  String _modeOf(String label) =>
      _modes[label] ?? (label == '아침' ? 'log' : 'plan');

  /// 끼니마다: 식단에 넣기 / 먹고 기록 (아침은 "거의 안 먹어요"도)
  Widget _mealModes() {
    final n = ref.watch(_mealsPerDayProvider).value ?? 3;
    final labels = mealSlotLabels[n] ?? mealSlotLabels[3]!;
    return SectionCard(
      title: '끼니마다 어떻게 할까요',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final l in labels)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 72,
                    child: Text(
                      l,
                      style: TossTextStyle.t6(
                        color: AppColors.title,
                        weight: TossFontWeight.semiBold,
                      ),
                    ),
                  ),
                  Expanded(
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        const ButtonSegment(
                          value: 'plan',
                          label: Text('식단에 넣기'),
                        ),
                        const ButtonSegment(value: 'log', label: Text('먹고 기록')),
                        if (l == '아침')
                          const ButtonSegment(
                            value: 'skip',
                            label: Text('안 먹어요'),
                          ),
                      ],
                      selected: {_modeOf(l)},
                      onSelectionChanged: (s) {
                        final next = {..._modes, l: s.first};
                        if (labels.every(
                          (x) =>
                              (next[x] ?? (x == '아침' ? 'log' : 'plan')) !=
                              'plan',
                        )) {
                          showSnack(context, '식단에 넣을 끼니를 하나 이상 남겨 주세요');
                          return;
                        }
                        setState(() => _modes[l] = s.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
          Text(
            wrapByWords(
              '먹고 기록하는 끼니는 메뉴를 정하지 않고 보통 한 끼 몫만 비워 둬요. '
              '기록할수록 그 몫이 몸에 맞춰져요.',
            ),
            style: TossTextStyle.st11(color: AppColors.sub),
          ),
        ],
      ),
    );
  }

  /// 첫날: 냉장고에 있는 주재료를 고르면 그걸 먼저 쓰게 짜요 (양은 안 물어요)
  Widget _haveSection() {
    final names = ref.watch(_mainIngredientsProvider).value ?? const <String>[];
    if (names.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: '냉장고에 있는 주재료 (선택)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final n in names.take(24))
                FilterChip(
                  label: Text(n),
                  selected: _have.contains(n),
                  showCheckmark: false,
                  onSelected: (on) =>
                      setState(() => on ? _have.add(n) : _have.remove(n)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            wrapByWords('고른 재료부터 쓰게 만들고, 나머지만 장보기에 넣어요. 양은 묻지 않아요.'),
            style: TossTextStyle.st11(color: AppColors.sub),
          ),
        ],
      ),
    );
  }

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
    // 가입하고 바로 온 길이면 뒤에 화면이 없어요. 뒤로 가면 식단표로 보내요.
    final canPop = context.canPop();
    return PopScope(
      canPop: !_working && canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_working) context.go('/plan');
      },
      child: Scaffold(
        backgroundColor: _working ? AppColors.surface : AppColors.page,
        appBar: AppBar(
          backgroundColor: _working ? AppColors.surface : AppColors.page,
          leading: _working || canPop
              ? null
              : BackButton(onPressed: () => context.go('/plan')),
          title: const Text('식단 만들기'),
        ),
        body: _working ? _progress() : _form(),
        bottomNavigationBar: _working
            ? null
            : BottomCta(
                child: FilledButton(
                  onPressed: _create,
                  child: Text(
                    (ref.watch(entitlementsProvider).value?.adRequired ?? false)
                        ? '광고 보고 식단 만들기'
                        : '식단 만들기',
                  ),
                ),
              ),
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
            const MascotHop(size: 150),
            const SizedBox(height: 24),
            AnimatedSwitcher(
              duration: TossDuration.normal,
              child: Text(
                _progressText,
                key: ValueKey(_progressText),
                style: TossTextStyle.t4(
                  color: AppColors.title,
                  weight: TossFontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '보통 10~30초 걸려요.',
              style: TossTextStyle.t6(color: AppColors.sub),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: 180,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: const LinearProgressIndicator(minHeight: 6),
              ),
            ),
            const SizedBox(height: 40),
            Text(
              '알고 계셨나요?',
              style: TossTextStyle.t6(
                color: AppColors.title,
                weight: TossFontWeight.semiBold,
              ),
            ),
            const SizedBox(height: 6),
            AnimatedSwitcher(
              duration: TossDuration.normal,
              child: Text(
                wrapByWords(_tips[(_ticks ~/ 4) % _tips.length]),
                key: ValueKey(_ticks ~/ 4),
                style: TossTextStyle.st11(color: AppColors.sub),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _switch({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(
      title,
      style: TossTextStyle.t6(
        color: AppColors.title,
        weight: TossFontWeight.semiBold,
      ),
    ),
    subtitle: Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(subtitle, style: TossTextStyle.st11(color: AppColors.sub)),
    ),
    value: value,
    onChanged: onChanged,
  );

  Widget _small(String text) => Text(
    text,
    style: TossTextStyle.st11(
      color: AppColors.sub,
      weight: TossFontWeight.semiBold,
    ),
  );

  /// 밀프렙 선택: 반복할 끼니와 며칠분씩 만들지
  List<Widget> _prepSection() {
    final loaded = ref.watch(_mealsPerDayProvider).value;
    final labels = mealSlotLabels[loaded ?? 3] ?? mealSlotLabels[3]!;
    final lunch = {labels.contains('점심') ? labels.indexOf('점심') : 0};
    // 끼니 수를 읽기 전에는 기본값만 보여 주고, 읽은 뒤에 선택을 정해요.
    final slots = loaded == null ? lunch : (_prepSlots ??= lunch);
    return [
      _switch(
        title: '밀프렙으로 만들기',
        subtitle: '고른 끼니를 같은 메뉴·같은 양으로 며칠씩 반복해요. 도시락을 한 번에 준비하기 좋아요.',
        value: _prep,
        onChanged: (v) => setState(() => _prep = v),
      ),
      if (_prep) ...[
        const SizedBox(height: 12),
        _small('반복할 끼니'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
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
        const SizedBox(height: 16),
        _small('한 번에 며칠분'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var n = 2; n <= _days; n++)
              ChoiceChip(
                label: Text('$n일분'),
                selected: _batchDays.clamp(2, _days) == n,
                onSelected: (_) => setState(() => _batchDays = n),
              ),
          ],
        ),
        const SizedBox(height: 12),
        NoticeBox(
          '반복 끼니에는 냉동해 두기 좋은 메뉴만 넣어요. '
          '냉동해 두고 먹기 전날 냉장실로 옮겨 녹이고, 녹인 건 다시 얼리지 마세요. '
          '$_days일이면 ${(_days / _batchDays.clamp(2, _days)).ceil()}번 만들어요.',
          icon: Icons.ac_unit,
        ),
      ],
    ];
  }

  Widget _form() {
    ref.watch(entitlementsProvider);
    ref.watch(currentPlanProvider);
    final start = _start;
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        const PageTitle(
          '어떤 식단을 만들까요?',
          description: '목표 열량과 단백질은 언제나 맞춰요.',
          padding: EdgeInsets.fromLTRB(20, 4, 20, 20),
        ),
        SectionCard(
          title: '시작일',
          trailing: Text(
            '${start.year == _today.year ? '' : '${start.year}년 '}'
            '${mdKo(start)} (${weekdayKo(start)})',
            style: TossTextStyle.st11(color: AppColors.primary),
          ),
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              const ButtonSegment(value: 'today', label: Text('오늘부터')),
              if (_nextStart != null)
                ButtonSegment(
                  value: 'next',
                  label: Text('이어서 ${mdKo(_nextStart!)}부터'),
                ),
              if (_isWeek)
                const ButtonSegment(value: 'monday', label: Text('다음 월요일부터')),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _startKind = s.first),
          ),
        ),
        SectionCard(
          padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _switch(
                title: '만들기 쉬운 요리 위주로',
                subtitle: '튀김·베이킹·김치 담그기처럼 손이 많이 가는 메뉴는 빼고 만들어요.',
                value: _easy,
                onChanged: (v) => setState(() => _easy = v),
              ),
              if (_hasLunch)
                _switch(
                  title: '점심은 도시락으로',
                  subtitle: '전날 저녁을 2인분 만들어 1인분을 싸요. 국물·면 없이 싸 가기 좋은 메뉴로 만들어요.',
                  value: _lunchbox,
                  onChanged: (v) => setState(() => _lunchbox = v),
                ),
              ..._prepSection(),
            ],
          ),
        ),
        _mealModes(),
        _haveSection(),
        if (_aiPlan)
          SectionCard(
            title: '요청 메모 (선택)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _note,
                  maxLength: 100,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: '예: 매운 건 빼고, 생선 요리는 자주',
                  ),
                ),
                Text(
                  '메뉴는 AI(Anthropic)가 골라요. 목표 숫자와 메뉴 조건만 보내고 이름·키·몸무게는 보내지 않아요. '
                  '메모에도 개인정보는 적지 말아 주세요.',
                  style: TossTextStyle.st12(color: AppColors.hint),
                ),
              ],
            ),
          )
        else
          SectionCard(
            onTap: () => context.push('/paywall'),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppEmoji('💡', size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '이번 식단은 기본 식단으로 만들어요',
                        style: TossTextStyle.t6(
                          color: AppColors.title,
                          weight: TossFontWeight.semiBold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '무료 AI 식단은 첫 식단에서 써 봤어요. 기본 식단도 목표 열량과 단백질은 똑같이 맞춰요. '
                        '프리미엄에서는 AI가 요청 메모까지 읽고 메뉴를 골라요.',
                        style: TossTextStyle.st11(color: AppColors.sub),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: TossColors.grey400),
              ],
            ),
          ),
      ],
    );
  }
}
