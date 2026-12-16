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
import 'macro_calculator.dart';

/// 3. 목표 입력. 처음 설정(editing=false)과 설정에서 고치기(editing=true)에 같이 써요.
class GoalScreen extends ConsumerStatefulWidget {
  const GoalScreen({super.key, this.editing = false});

  final bool editing;

  @override
  ConsumerState<GoalScreen> createState() => _GoalScreenState();
}

class _GoalScreenState extends ConsumerState<GoalScreen> {
  final _kcal = TextEditingController(text: '2000');
  final _protein = TextEditingController(text: '130');
  final _carb = TextEditingController(text: '220');
  final _fat = TextEditingController(text: '60');
  int _meals = 3;
  String? _workout;
  int _household = 1;
  final Set<String> _allergens = {};
  final List<FoodRef> _dislikes = [];
  final Set<String> _cuisines = {};
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await ref.read(repositoryProvider).getProfile();
      if (p != null && mounted) {
        setState(() {
          _kcal.text = '${p.kcal}';
          _protein.text = fmt(p.proteinG);
          _carb.text = fmt(p.carbG);
          _fat.text = fmt(p.fatG);
          _meals = p.mealsPerDay;
          _workout = p.workoutTime;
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
    for (final c in [_kcal, _protein, _carb, _fat]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final kcal = int.tryParse(_kcal.text) ?? 0;
    final p = double.tryParse(_protein.text) ?? -1;
    final c = double.tryParse(_carb.text) ?? -1;
    final f = double.tryParse(_fat.text) ?? -1;
    if (kcal < minKcal) {
      showSnack(context, '하루 열량은 안전을 위해 $minKcal kcal 이상으로 정해 주세요.');
      return;
    }
    if (p < 0 || c < 0 || f < 0) {
      showSnack(context, '탄수화물·단백질·지방을 숫자로 넣어 주세요.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(repositoryProvider)
          .saveProfile(
            Profile(
              kcal: kcal,
              proteinG: p,
              carbG: c,
              fatG: f,
              mealsPerDay: _meals,
              workoutTime: _workout,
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
        ref.read(sessionProvider.notifier).profileSaved();
        context.go('/plan');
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

  Future<void> _openCalculator() async {
    final t = await showModalBottomSheet<MacroTargets>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _CalculatorSheet(),
    );
    if (t == null) return;
    setState(() {
      _kcal.text = '${t.kcal}';
      _protein.text = '${t.proteinG}';
      _carb.text = '${t.carbG}';
      _fat.text = '${t.fatG}';
    });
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
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (!widget.editing)
                  const PageTitle(
                    '하루 목표를 알려주세요',
                    description: '이 숫자에 맞춰 끼니마다 메뉴와 양을 정해요.',
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 20),
                  ),
                SectionCard(
                  title: '하루 목표',
                  trailing: TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _openCalculator,
                    icon: const Icon(Icons.calculate_outlined, size: 18),
                    label: const Text('계산 도우미'),
                  ),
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
                ),
                SectionCard(
                  title: '하루 끼니 수',
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      for (final n in [2, 3, 4, 5])
                        ButtonSegment(value: n, label: Text('$n끼')),
                    ],
                    selected: {_meals},
                    onSelectionChanged: (s) => setState(() => _meals = s.first),
                  ),
                ),
                SectionCard(
                  title: '운동 시간대',
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in workoutTimes.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: _workout == e.key,
                          onSelected: (v) =>
                              setState(() => _workout = v ? e.key : null),
                        ),
                    ],
                  ),
                ),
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
            ),
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: _saving || _loading ? null : _save,
          child: Text(widget.editing ? '저장하기' : '저장하고 식단 만들러 가기'),
        ),
      ),
    );
  }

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

class _CalculatorSheet extends StatefulWidget {
  const _CalculatorSheet();

  @override
  State<_CalculatorSheet> createState() => _CalculatorSheetState();
}

class _CalculatorSheetState extends State<_CalculatorSheet> {
  Sex _sex = Sex.male;
  final _age = TextEditingController(text: '28');
  final _height = TextEditingController(text: '175');
  final _weight = TextEditingController(text: '72');
  Activity _activity = Activity.moderate;
  Goal _goal = Goal.maintain;

  @override
  void dispose() {
    _age.dispose();
    _height.dispose();
    _weight.dispose();
    super.dispose();
  }

  MacroTargets? get _result {
    final age = int.tryParse(_age.text);
    final h = double.tryParse(_height.text);
    final w = double.tryParse(_weight.text);
    if (age == null || h == null || w == null) return null;
    if (age < 14 || age > 90 || h < 120 || h > 230 || w < 30 || w > 250) {
      return null;
    }
    return calculateTargets(
      sex: _sex,
      age: age,
      heightCm: h,
      weightKg: w,
      activity: _activity,
      goal: _goal,
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '목표 계산 도우미',
              style: TossTextStyle.t4(
                color: AppColors.title,
                weight: TossFontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '키·몸무게·나이는 이 기기 안에서만 계산하고 저장하거나 보내지 않아요.',
              style: TossTextStyle.st11(color: AppColors.sub),
            ),
            const SizedBox(height: 20),
            SegmentedButton<Sex>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: Sex.male, label: Text('남성')),
                ButtonSegment(value: Sex.female, label: Text('여성')),
              ],
              selected: {_sex},
              onSelectionChanged: (s) => setState(() => _sex = s.first),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _field(_age, '나이', '세')),
                const SizedBox(width: 8),
                Expanded(child: _field(_height, '키', 'cm')),
                const SizedBox(width: 8),
                Expanded(child: _field(_weight, '몸무게', 'kg')),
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
            const SizedBox(height: 12),
            SegmentedButton<Goal>(
              showSelectedIcon: false,
              segments: [
                for (final g in Goal.values)
                  ButtonSegment(value: g, label: Text(g.label)),
              ],
              selected: {_goal},
              onSelectionChanged: (s) => setState(() => _goal = s.first),
            ),
            const SizedBox(height: 20),
            NoticeBox(
              r != null
                  ? '하루 ${r.kcal}kcal · 탄수화물 ${r.carbG}g · '
                        '단백질 ${r.proteinG}g · 지방 ${r.fatG}g'
                  : '나이·키·몸무게를 확인해 주세요.',
              tone: r != null ? NoticeTone.info : NoticeTone.neutral,
              icon: r != null ? Icons.check_circle : Icons.info_outline,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: r == null ? null : () => Navigator.pop(context, r),
              child: const Text('이 목표 쓰기'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, String unit) =>
      TextField(
        controller: c,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label, suffixText: unit),
      );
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
        final r = await ref.read(repositoryProvider).searchFoods(q.trim());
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
