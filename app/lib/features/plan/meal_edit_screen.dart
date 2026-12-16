import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'plan_state.dart';

/// 편집 중인 한 줄: 카탈로그 메뉴(양 조절) 또는 직접 입력
class _Row {
  _Row.dish(this.name, this.dishId, this.portion, this.per) : custom = null;
  _Row.custom(CustomItemInput c)
    : name = c.name,
      dishId = null,
      portion = 1,
      per = Nutrition(
        kcal: c.kcal,
        proteinG: c.proteinG,
        carbG: c.carbG,
        fatG: c.fatG,
      ),
      custom = c;

  final String name;
  final int? dishId;
  double portion;

  /// 1인분 영양 (메뉴) 또는 입력한 영양 (직접 입력)
  final Nutrition per;
  final CustomItemInput? custom;

  Nutrition get total => Nutrition(
    kcal: per.kcal * portion,
    proteinG: per.proteinG * portion,
    carbG: per.carbG * portion,
    fatG: per.fatG * portion,
  );

  MealItemInput toInput() =>
      custom ?? DishItemInput(dishId: dishId!, portion: portion);
}

/// 8. 먹은 걸로 고치기: 메뉴 검색 또는 직접 입력, 양 조절, 바뀐 내용 안내
class MealEditScreen extends ConsumerStatefulWidget {
  const MealEditScreen({super.key, required this.mealId});

  final int mealId;

  @override
  ConsumerState<MealEditScreen> createState() => _MealEditScreenState();
}

class _MealEditScreenState extends ConsumerState<MealEditScreen> {
  final List<_Row> _rows = [];
  bool _ready = false;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    final meal = ref.read(currentPlanProvider).value?.meal(widget.mealId);
    if (meal != null) {
      for (final i in meal.items) {
        if (i.isCustom) {
          _rows.add(
            _Row.custom(
              CustomItemInput(
                name: i.name,
                kcal: i.nutrition.kcal,
                proteinG: i.nutrition.proteinG,
                carbG: i.nutrition.carbG,
                fatG: i.nutrition.fatG,
              ),
            ),
          );
        } else {
          final p = i.portion <= 0 ? 1.0 : i.portion;
          _rows.add(
            _Row.dish(
              i.name,
              i.dishId,
              i.portion,
              Nutrition(
                kcal: i.nutrition.kcal / p,
                proteinG: i.nutrition.proteinG / p,
                carbG: i.nutrition.carbG / p,
                fatG: i.nutrition.fatG / p,
              ),
            ),
          );
        }
      }
    }
    _ready = true;
  }

  Nutrition get _sum {
    var k = 0.0, p = 0.0, c = 0.0, f = 0.0;
    for (final r in _rows) {
      final t = r.total;
      k += t.kcal;
      p += t.proteinG;
      c += t.carbG;
      f += t.fatG;
    }
    return Nutrition(kcal: k, proteinG: p, carbG: c, fatG: f);
  }

  Future<void> _save() async {
    final view = ref.read(currentPlanProvider).value;
    if (view == null) return;
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(repositoryProvider)
          .updateMeal(
            view.plan.id,
            widget.mealId,
            state: _rows.isEmpty ? 'skipped' : 'eaten',
            items: _rows.isEmpty ? null : [for (final r in _rows) r.toInput()],
          );
      ref.read(currentPlanProvider.notifier).replaceDay(r.day);
      if (!mounted) return;
      final lines = [
        '먹은 걸로 기록했어요. 남은 끼니의 양을 다시 맞췄어요.',
        if (r.carryOver != null) r.carryOver!.message,
        if (r.shoppingChanged) '장보기 목록도 바뀌었어요.',
      ];
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('반영했어요'),
          content: Text(lines.join('\n\n')),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          actions: [
            FilledButton(onPressed: () => ctx.pop(), child: const Text('확인')),
          ],
        ),
      );
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addDish() async {
    final dish = await showModalBottomSheet<Dish>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const DishSearchSheet(),
    );
    if (dish != null) {
      setState(
        () => _rows.add(_Row.dish(dish.name, dish.id, 1.0, dish.perServing)),
      );
    }
  }

  Future<void> _addCustom() async {
    final c = await showModalBottomSheet<CustomItemInput>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _CustomSheet(),
    );
    if (c != null) setState(() => _rows.add(_Row.custom(c)));
  }

  @override
  Widget build(BuildContext context) {
    final sum = _sum;
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('실제로 먹은 것'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          const PageTitle(
            '무엇을 먹었나요?',
            description: '먹은 메뉴와 양으로 고쳐 주세요.\n저장하면 같은 날 남은 끼니의 양을 다시 맞춰요.',
            padding: EdgeInsets.fromLTRB(20, 4, 20, 20),
          ),
          SectionCard(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                    child: Text(
                      '아직 메뉴가 없어요. 이대로 저장하면 안 먹은 끼니가 돼요.',
                      style: TossTextStyle.st11(color: AppColors.hint),
                    ),
                  ),
                for (final r in _rows) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.name,
                                style: TossTextStyle.t5(
                                  color: AppColors.title,
                                  weight: TossFontWeight.semiBold,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: '빼기',
                              onPressed: () => setState(() => _rows.remove(r)),
                              icon: const Icon(
                                Icons.close,
                                size: 20,
                                color: TossColors.grey400,
                              ),
                            ),
                          ],
                        ),
                        if (r.custom == null)
                          Row(
                            children: [
                              SizedBox(
                                width: 64,
                                child: Text(
                                  '양 ${(r.portion * 100).round()}%',
                                  style: TossTextStyle.st11(
                                    color: AppColors.primary,
                                    weight: TossFontWeight.semiBold,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Slider(
                                  value: r.portion.clamp(0.3, 3.0),
                                  min: 0.3,
                                  max: 3.0,
                                  divisions: 27,
                                  onChanged: (v) => setState(
                                    () => r.portion = (v * 10).round() / 10,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        MacroLine(r.total),
                      ],
                    ),
                  ),
                  const Divider(indent: 20, endIndent: 20),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _addDish,
                          icon: const Icon(Icons.search, size: 20),
                          label: const Text('메뉴 검색'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _addCustom,
                          icon: const Icon(Icons.edit_note, size: 20),
                          label: const Text('직접 입력'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SectionCard(
            child: Row(
              children: [
                Text(
                  '이 끼니 합계',
                  style: TossTextStyle.t6(
                    color: AppColors.title,
                    weight: TossFontWeight.semiBold,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: MacroLine(sum),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_rows.isEmpty ? '안 먹은 걸로 저장하기' : '저장하고 다시 맞추기'),
        ),
      ),
    );
  }
}

/// 메뉴 검색 시트 (먹은 걸로 고치기에서 씀)
class DishSearchSheet extends ConsumerStatefulWidget {
  const DishSearchSheet({super.key});

  @override
  ConsumerState<DishSearchSheet> createState() => _DishSearchSheetState();
}

class _DishSearchSheetState extends ConsumerState<DishSearchSheet> {
  List<Dish> _results = [];
  Timer? _debounce;

  void _search(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (q.trim().isEmpty) return;
      try {
        final r = await ref.read(repositoryProvider).searchDishes(q.trim());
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
      height: MediaQuery.of(context).size.height * 0.75,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '메뉴 이름 (예: 김치찌개, 닭가슴살)',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: _search,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  for (final d in _results)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(d.name),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: MacroLine(d.perServing),
                      ),
                      trailing: Text(
                        slotRoleNames[d.slotRole] ?? '',
                        style: TossTextStyle.st12(color: AppColors.hint),
                      ),
                      onTap: () => Navigator.pop(context, d),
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

class _CustomSheet extends StatefulWidget {
  const _CustomSheet();

  @override
  State<_CustomSheet> createState() => _CustomSheetState();
}

class _CustomSheetState extends State<_CustomSheet> {
  final _name = TextEditingController();
  final _kcal = TextEditingController();
  final _p = TextEditingController();
  final _c = TextEditingController();
  final _f = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _kcal, _p, _c, _f]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kcal = double.tryParse(_kcal.text);
    final ok = _name.text.trim().isNotEmpty && kcal != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '직접 입력',
            style: TossTextStyle.t4(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '숫자를 모르면 "메뉴 검색"으로 비슷한 메뉴를 골라 주세요.',
            style: TossTextStyle.st11(color: AppColors.sub),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _name,
            maxLength: 100,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: '이름',
              hintText: '예: 편의점 샌드위치',
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _num(_kcal, '열량', 'kcal')),
              const SizedBox(width: 6),
              Expanded(child: _num(_c, '탄수화물', 'g')),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _num(_p, '단백질', 'g')),
              const SizedBox(width: 6),
              Expanded(child: _num(_f, '지방', 'g')),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: ok
                ? () => Navigator.pop(
                    context,
                    CustomItemInput(
                      name: _name.text.trim(),
                      kcal: kcal,
                      proteinG: double.tryParse(_p.text) ?? 0,
                      carbG: double.tryParse(_c.text) ?? 0,
                      fatG: double.tryParse(_f.text) ?? 0,
                    ),
                  )
                : null,
            child: const Text('추가하기'),
          ),
        ],
      ),
    );
  }

  Widget _num(TextEditingController c, String label, String unit) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(labelText: label, suffixText: unit),
  );
}
