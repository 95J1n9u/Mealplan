import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/auth/session.dart';
import '../../core/models/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../../core/storage/local_store.dart';
import '../../core/ui/emoji.dart';
import '../plan/plan_state.dart';
import '../weight/weight_log.dart';
import 'macro_calculator.dart';
import '../../core/ui/text_wrap.dart';

/// 3. 목표 입력. 처음 설정(editing=false)과 설정에서 고치기(editing=true)에 같이 써요.
class GoalScreen extends ConsumerStatefulWidget {
  const GoalScreen({super.key, this.editing = false, this.weightKg});

  final bool editing;

  /// 몸무게 기록에서 "목표 다시 계산하기"로 왔으면 그 몸무게
  final double? weightKg;

  @override
  ConsumerState<GoalScreen> createState() => _GoalScreenState();
}

class _GoalScreenState extends ConsumerState<GoalScreen> {
  // 목표 방향과 몸 정보 (몸 정보는 기기 안에만)
  Goal? _goal;
  // 미리 골라 두지 않아요: 남성이 골라져 있어서 여성이 그냥 지나치면 목표가 크게 달라졌어요
  Sex? _sex;
  final _age = TextEditingController();
  final _height = TextEditingController();
  final _weight = TextEditingController();
  Activity _activity = Activity.light;
  // 숫자 직접 입력 (옵션)
  bool _manual = false;
  final _kcal = TextEditingController(text: '2000');
  final _protein = TextEditingController(text: '130');
  final _carb = TextEditingController(text: '220');
  final _fat = TextEditingController(text: '60');
  int _meals = 3;
  int _household = 1;
  final Set<String> _allergens = {};
  final List<FoodRef> _dislikes = [];
  final Set<String> _cuisines = {};
  // 처음 설정에서 덜 중요한 칸(함께 먹는 사람·싫어하는 재료·음식 종류)을 펼쳤는지
  bool _more = false;
  // 처음 설정: 식단에 넣을 끼니 (나머지는 먹고 기록). 아침은 기본으로 빼 둬요.
  final Set<String> _planned = {
    for (final l in mealSlotLabels.values.expand((x) => x))
      if (l != '아침') l,
  };
  bool _loading = true;
  bool _saving = false;
  final _scroll = ScrollController();
  final _goalKey = GlobalKey();
  final _bodyKey = GlobalKey();

  /// 빠뜨린 칸이 보이게 화면을 옮겨요 (저장 버튼은 늘 보여서 어디가 빠졌는지 안 보였어요).
  Future<void> _showCard(GlobalKey key) async {
    const time = Duration(milliseconds: 250);
    if (key.currentContext == null && _scroll.hasClients) {
      await _scroll.animateTo(0, duration: time, curve: Curves.easeOut);
    }
    final card = key.currentContext;
    if (card != null && card.mounted) {
      await Scrollable.ensureVisible(card, duration: time, alignment: 0.05);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final body = BodyInfo.fromJson(
      ref.read(localStoreProvider).getJson(Keys.bodyInfo),
    );
    if (body != null) {
      _sex = body.sex;
      _age.text = '${body.age}';
      _height.text = fmt(body.heightCm);
      _weight.text = fmtKg(widget.weightKg ?? body.weightKg);
      _activity = body.activity;
    }
    try {
      final p = await ref.read(repositoryProvider).getProfile();
      if (p != null && mounted) {
        setState(() {
          _goal = Goal.fromKey(p.goalType);
          _kcal.text = '${p.kcal}';
          _protein.text = fmt(p.proteinG);
          _carb.text = fmt(p.carbG);
          _fat.text = fmt(p.fatG);
          // 몸 정보로 계산한 숫자와 다르면 직접 고친 숫자예요.
          // 처음 설정이거나 몸 정보가 없으면 몸 정보로 계산하는 화면부터 보여줘요.
          final goal = _goal;
          _manual =
              widget.editing &&
              widget.weightKg == null &&
              goal != null &&
              body != null &&
              !body.targets(goal).sameAs(p.kcal, p.proteinG, p.carbG, p.fatG);
          _meals = p.mealsPerDay;
          _household = p.householdSize;
          _allergens.addAll(p.allergenCodes);
          _cuisines.addAll(p.cuisines);
          _dislikes.addAll(p.dislikeFoods);
        });
      }
    } catch (_) {
      // 처음 입력이면 기본값으로 시작해요.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final c in [_age, _height, _weight, _kcal, _protein, _carb, _fat]) {
      c.dispose();
    }
    super.dispose();
  }

  BodyInfo? get _body {
    final age = int.tryParse(_age.text);
    final h = double.tryParse(_height.text);
    final w = double.tryParse(_weight.text);
    final sex = _sex;
    if (sex == null || age == null || h == null || w == null) return null;
    final b = BodyInfo(
      sex: sex,
      age: age,
      heightCm: h,
      weightKg: w,
      activity: _activity,
    );
    return b.valid ? b : null;
  }

  /// 몸 정보와 목표 방향으로 계산한 하루 목표. 아직 다 안 넣었으면 null.
  MacroTargets? get _computed {
    final goal = _goal;
    final body = _body;
    if (goal == null || body == null) return null;
    return body.targets(goal);
  }

  void _useManual(bool manual) {
    final t = _computed;
    setState(() {
      _manual = manual;
      // 직접 입력으로 바꿀 때는 지금 계산한 숫자에서 시작해요.
      if (manual && t != null) {
        _kcal.text = '${t.kcal}';
        _protein.text = '${t.proteinG}';
        _carb.text = '${t.carbG}';
        _fat.text = '${t.fatG}';
      }
    });
  }

  Future<void> _save() async {
    int kcal;
    double p, c, f;
    final body = _body;
    if (_manual) {
      kcal = int.tryParse(_kcal.text) ?? 0;
      p = double.tryParse(_protein.text) ?? -1;
      c = double.tryParse(_carb.text) ?? -1;
      f = double.tryParse(_fat.text) ?? -1;
      if (kcal < minKcal) {
        showSnack(context, '하루 열량은 안전을 위해 $minKcal kcal 이상으로 정해 주세요.');
        return;
      }
      if (p < 0 || c < 0 || f < 0) {
        showSnack(context, '탄수화물·단백질·지방을 숫자로 넣어 주세요.');
        return;
      }
    } else {
      if (_goal == null) {
        showSnack(context, '목표를 골라 주세요.');
        unawaited(_showCard(_goalKey));
        return;
      }
      final t = _computed;
      if (t == null) {
        showSnack(context, _sex == null ? '성별을 골라 주세요.' : '나이·키·몸무게를 확인해 주세요.');
        unawaited(_showCard(_bodyKey));
        return;
      }
      kcal = t.kcal;
      p = t.proteinG.toDouble();
      c = t.carbG.toDouble();
      f = t.fatG.toDouble();
    }
    setState(() => _saving = true);
    try {
      // 몸 정보는 이 기기에만 저장해요. 서버에는 방향과 숫자만 보내요.
      if (body != null) {
        await ref
            .read(localStoreProvider)
            .setJson(Keys.bodyInfo, body.toJson());
        // 몸무게가 처음이거나 달라졌으면 몸무게 기록에도 남겨요 (이 기기에만)
        final log = await ref.read(weightLogProvider.future);
        if (log.isEmpty || log.last.kg != body.weightKg) {
          await ref.read(weightLogProvider.notifier).put(body.weightKg);
        }
      }
      await ref
          .read(repositoryProvider)
          .saveProfile(
            Profile(
              kcal: kcal,
              proteinG: p,
              carbG: c,
              fatG: f,
              mealsPerDay: _meals,
              goalType: _goal?.key,
              householdSize: _household,
              allergenCodes: _allergens.toList(),
              dislikeFoodIds: [for (final d in _dislikes) d.id],
              cuisines: _cuisines.toList(),
            ),
          );
      if (!mounted) return;
      if (widget.editing) {
        showSnack(context, '목표를 저장했어요. 다음에 만드는 식단부터 적용돼요.');
        context.pop();
      } else {
        // 처음이면 다른 걸 묻지 않고 바로 첫 식단을 만들어요 (기본 설정: 아침은 먹고 기록, 쉬운 요리).
        // 입맛 고르기는 첫 식단을 본 뒤 식단표 카드로 권해요. 식단이 이미 있으면 식단표로 가요.
        await ref.read(localStoreProvider).setJson(Keys.mealModes, {
          for (final l in _slotLabels) l: _planned.contains(l) ? 'plan' : 'log',
        });
        await ref.read(sessionProvider.notifier).profileSaved();
        var first = false;
        try {
          first = await ref.read(currentPlanProvider.future) == null;
        } on ApiException {
          // 못 받았으면 식단표가 다시 시도하는 길을 보여 줘요
        }
        if (mounted) context.go(first ? '/create?quick=1' : '/plan');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'consent_required') {
        ref.read(sessionProvider.notifier).needConsentAgain();
      } else {
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addDislike() async {
    final food = await showModalBottomSheet<FoodRef>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _FoodSearchSheet(),
    );
    if (food != null && !_dislikes.any((d) => d.id == food.id)) {
      setState(() => _dislikes.add(food));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: Text(widget.editing ? '목표 수정' : '목표 입력'),
        automaticallyImplyLeading: widget.editing,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              controller: _scroll,
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (!widget.editing)
                  const PageTitle(
                    '하루에 얼마나 먹으면 좋을까요?',
                    description: '몇 가지만 알려 주시면 양을 계산해서\n바로 3일 식단을 만들어 드려요.',
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 20),
                  ),
                SectionCard(
                  key: _goalKey,
                  title: '목표',
                  child: Column(
                    children: [
                      for (final g in Goal.values)
                        GoalOption(
                          goal: g,
                          selected: _goal == g,
                          onTap: () => setState(() => _goal = g),
                        ),
                    ],
                  ),
                ),
                if (!_manual) _bodyCard(),
                _targetCard(),
                SectionCard(
                  title: '하루 끼니 수',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: [
                          for (final n in [2, 3, 4, 5])
                            ButtonSegment(value: n, label: Text('$n끼')),
                        ],
                        selected: {_meals},
                        onSelectionChanged: (s) =>
                            setState(() => _meals = s.first),
                      ),
                      if (!widget.editing) ..._plannedMeals(),
                    ],
                  ),
                ),
                SectionCard(
                  title: '알레르기',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '고른 재료는 어떤 경우에도 식단에 넣지 않아요.',
                        style: TossTextStyle.st11(color: AppColors.sub),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final e in allergenNames.entries)
                            FilterChip(
                              label: Text(e.value),
                              selected: _allergens.contains(e.key),
                              onSelected: (v) => setState(
                                () => v
                                    ? _allergens.add(e.key)
                                    : _allergens.remove(e.key),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                // 처음에는 꼭 필요한 것만 물어요. 나머지는 펼치거나 나중에 설정에서 골라요.
                if (!widget.editing && !_more)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextButton.icon(
                      onPressed: () => setState(() => _more = true),
                      icon: const Icon(Icons.expand_more, size: 20),
                      label: const Text('더 맞추기 (안 골라도 돼요)'),
                    ),
                  )
                else ...[
                  SectionCard(
                    title: '함께 먹는 사람 (나 포함)',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '장보기 양에만 반영돼요.\n가족 몫은 1인분으로 계산해요.',
                                style: TossTextStyle.st11(color: AppColors.sub),
                              ),
                            ),
                            _stepButton(
                              Icons.remove,
                              _household > 1
                                  ? () => setState(() => _household--)
                                  : null,
                            ),
                            SizedBox(
                              width: 44,
                              child: Text(
                                '$_household명',
                                textAlign: TextAlign.center,
                                style: TossTextStyle.t5(
                                  color: AppColors.title,
                                  weight: TossFontWeight.bold,
                                ),
                              ),
                            ),
                            _stepButton(
                              Icons.add,
                              _household < 6
                                  ? () => setState(() => _household++)
                                  : null,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SectionCard(
                    title: '싫어하는 재료',
                    trailing: TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _addDislike,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('추가'),
                    ),
                    child: _dislikes.isEmpty
                        ? Text(
                            '아직 없어요. 빼고 싶은 재료를 추가해 보세요.',
                            style: TossTextStyle.st11(color: AppColors.hint),
                          )
                        : Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final d in _dislikes)
                                InputChip(
                                  label: Text(d.name),
                                  deleteIconColor: TossColors.grey500,
                                  onDeleted: () =>
                                      setState(() => _dislikes.remove(d)),
                                ),
                            ],
                          ),
                  ),
                  SectionCard(
                    title: '좋아하는 음식 종류',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '고르지 않으면 전부 섞어서 만들어요.',
                          style: TossTextStyle.st11(color: AppColors.sub),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final e in cuisineNames.entries)
                              FilterChip(
                                label: Text(e.value),
                                selected: _cuisines.contains(e.key),
                                onSelected: (v) => setState(
                                  () => v
                                      ? _cuisines.add(e.key)
                                      : _cuisines.remove(e.key),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: _saving || _loading ? null : _save,
          child: Text(widget.editing ? '저장하기' : '저장하고 식단 받기'),
        ),
      ),
    );
  }

  List<String> get _slotLabels => mealSlotLabels[_meals] ?? mealSlotLabels[3]!;

  /// 처음 설정: 집에서 만들어 먹을 끼니만 식단에 넣어요. 나머지는 먹고 나서 기록만 해요.
  List<Widget> _plannedMeals() => [
    const SizedBox(height: 16),
    Text(
      '식단에 넣을 끼니',
      style: TossTextStyle.t6(
        color: AppColors.title,
        weight: TossFontWeight.semiBold,
      ),
    ),
    const SizedBox(height: 4),
    Text(
      wrapByWords('회사나 밖에서 먹는 끼니는 빼 주세요. 뺀 끼니는 먹고 나서 기록만 해요.'),
      style: TossTextStyle.st11(color: AppColors.sub),
    ),
    const SizedBox(height: 10),
    Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final l in _slotLabels)
          FilterChip(
            label: Text(l),
            selected: _planned.contains(l),
            onSelected: (on) {
              if (!on && _slotLabels.where(_planned.contains).length <= 1) {
                showSnack(context, '식단에 넣을 끼니를 하나 이상 남겨 주세요');
                return;
              }
              setState(() => on ? _planned.add(l) : _planned.remove(l));
            },
          ),
      ],
    ),
  ];

  Widget _bodyCard() => SectionCard(
    key: _bodyKey,
    title: '내 몸 정보',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          wrapByWords('키·몸무게·나이는 이 기기 안에서만 계산하고 서버로 보내지 않아요.'),
          style: TossTextStyle.st11(color: AppColors.sub),
        ),
        const SizedBox(height: 12),
        SegmentedButton<Sex>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: Sex.male, label: Text('남성')),
            ButtonSegment(value: Sex.female, label: Text('여성')),
          ],
          emptySelectionAllowed: true,
          selected: {?_sex},
          onSelectionChanged: (s) => setState(() => _sex = s.firstOrNull),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _bodyField(_age, '나이', '세')),
            const SizedBox(width: 8),
            Expanded(child: _bodyField(_height, '키', 'cm')),
            const SizedBox(width: 8),
            Expanded(child: _bodyField(_weight, '몸무게', 'kg')),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<Activity>(
          initialValue: _activity,
          decoration: const InputDecoration(labelText: '활동량'),
          items: [
            for (final a in Activity.values)
              DropdownMenuItem(value: a, child: Text(a.label)),
          ],
          onChanged: (a) => setState(() => _activity = a ?? _activity),
        ),
      ],
    ),
  );

  Widget _targetCard() {
    final switchButton = TextButton(
      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      onPressed: () => _useManual(!_manual),
      child: Text(_manual ? '몸 정보로 계산하기' : '숫자 직접 입력'),
    );
    if (_manual) {
      return SectionCard(
        title: '하루 목표',
        trailing: switchButton,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: _num(_kcal, '열량', 'kcal')),
                const SizedBox(width: 8),
                Expanded(child: _num(_carb, '탄수화물', 'g')),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _num(_protein, '단백질', 'g')),
                const SizedBox(width: 8),
                Expanded(child: _num(_fat, '지방', 'g')),
              ],
            ),
          ],
        ),
      );
    }
    final t = _computed;
    return SectionCard(
      title: '하루 목표',
      // 처음 설정할 때는 몸 정보로만 계산해요. 직접 입력은 목표 수정에서.
      trailing: widget.editing ? switchButton : null,
      child: t == null
          ? Text(
              _goal == null ? '목표를 고르면 계산해 드려요.' : '성별·나이·키·몸무게를 넣으면 계산해 드려요.',
              style: TossTextStyle.st11(color: AppColors.hint),
            )
          : TargetSummary(targets: t),
    );
  }

  Widget _bodyField(TextEditingController c, String label, String unit) =>
      TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label, suffixText: unit),
      );

  Widget _stepButton(IconData icon, VoidCallback? onTap) => IconButton.filled(
    style: IconButton.styleFrom(
      backgroundColor: AppColors.fill,
      foregroundColor: TossColors.grey700,
      disabledBackgroundColor: TossColors.grey50,
      disabledForegroundColor: TossColors.grey300,
    ),
    onPressed: onTap,
    icon: Icon(icon, size: 20),
  );

  Widget _num(TextEditingController c, String label, String unit) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
    style: TossTextStyle.t5(
      color: AppColors.title,
      weight: TossFontWeight.semiBold,
    ),
    decoration: InputDecoration(labelText: label, suffixText: unit),
  );
}

/// 목표 방향 하나. 고르면 파란 테두리와 연한 배경이에요.
class GoalOption extends StatelessWidget {
  const GoalOption({
    super.key,
    required this.goal,
    required this.selected,
    required this.onTap,
  });

  final Goal goal;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.primaryWeak : AppColors.fill,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? AppColors.primary : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                AppEmoji(goal.emoji, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goal.label,
                        style: TossTextStyle.t6(
                          color: AppColors.title,
                          weight: TossFontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        goal.description,
                        style: TossTextStyle.st11(color: AppColors.sub),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  const Icon(Icons.check_circle, color: AppColors.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 계산한 하루 목표: 열량을 크게, 탄단지를 아래에.
class TargetSummary extends StatelessWidget {
  const TargetSummary({super.key, required this.targets});

  final MacroTargets targets;

  @override
  Widget build(BuildContext context) {
    final t = targets;
    Widget macro(String label, int g, Color color) => Expanded(
      child: Column(
        children: [
          Text(label, style: TossTextStyle.st11(color: AppColors.sub)),
          const SizedBox(height: 2),
          Text(
            '${g}g',
            style: TossTextStyle.t5(color: color, weight: TossFontWeight.bold),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '하루 ${t.kcal}kcal',
          style: TossTextStyle.t3(
            color: AppColors.title,
            weight: TossFontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            macro('탄수화물', t.carbG, MacroColors.carb),
            macro('단백질', t.proteinG, MacroColors.protein),
            macro('지방', t.fatG, MacroColors.fat),
          ],
        ),
      ],
    );
  }
}

class _FoodSearchSheet extends ConsumerStatefulWidget {
  const _FoodSearchSheet();

  @override
  ConsumerState<_FoodSearchSheet> createState() => _FoodSearchSheetState();
}

class _FoodSearchSheetState extends ConsumerState<_FoodSearchSheet> {
  List<FoodRef> _results = [];
  Timer? _debounce;

  void _search(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (q.trim().isEmpty) return;
      try {
        final r = await ref.read(repositoryProvider).searchDislikes(q.trim());
        if (mounted) setState(() => _results = r);
      } catch (e) {
        if (mounted) showError(context, e);
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.7,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '재료 이름 (예: 오이, 고수)',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: _search,
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final f in _results)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(f.name),
                      onTap: () => Navigator.pop(context, f),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
