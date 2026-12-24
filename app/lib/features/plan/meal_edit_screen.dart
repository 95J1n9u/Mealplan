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

import 'package:image_picker/image_picker.dart';

import '../settings/settings_screen.dart' show entitlementsProvider;
import 'meal_actions.dart';
import 'meal_photos.dart';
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
  // 이번에 찍은 사진 (저장하면 이 폰에만 보관해요)
  XFile? _photo;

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
      if (r.replannedFrom != null) {
        await ref.read(currentPlanProvider.notifier).reload();
      }
      if (!mounted) return;
      final lines = [
        replanText(r) ??
            (_rows.isEmpty
                ? '안 먹은 걸로 기록했어요.'
                : '먹은 걸로 기록했어요. 다른 끼니 메뉴는 그대로예요.'),
        if (r.day.advice case final a?) a.message,
      ];
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(r.lunchboxGone ? '내일 도시락이 없어졌어요' : '기록했어요'),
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
    final picked = await showModalBottomSheet<EatenOption>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const EatenSearchSheet(),
    );
    if (picked == null) return;
    _addOption(picked);
  }

  void _addOption(EatenOption picked) {
    setState(() {
      if (picked.dishId != null) {
        _rows.add(
          _Row.dish(picked.name, picked.dishId, 1.0, picked.perServing),
        );
      } else {
        final n = picked.perServing;
        _rows.add(
          _Row.custom(
            CustomItemInput(
              name: picked.maker == null
                  ? picked.name
                  : '${picked.name} (${picked.maker})',
              kcal: n.kcal,
              proteinG: n.proteinG,
              carbG: n.carbG,
              fatG: n.fatG,
            ),
          ),
        );
      }
    });
  }

  /// 사진으로 찾기 (구독): 찍거나 앨범에서 고르면 AI가 음식 이름만 알아내고, 영양은 서버 DB 값으로 후보를 보여 줘요.
  Future<void> _addPhoto() async {
    final premium = ref.read(entitlementsProvider).value?.premium ?? false;
    if (!premium) {
      await askUpgrade(context, '사진으로 기록하기는 구독에서 쓸 수 있어요', action: '구독 알아보기');
      return;
    }
    // 지금 찍거나, 앨범에 있는 사진을 골라요
    final gallery = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('사진 찍기'),
              onTap: () => Navigator.pop(context, false),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('앨범에서 고르기'),
              onTap: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (gallery == null || !mounted) return;
    final photos = ref.read(mealPhotosProvider);
    final XFile? photo;
    try {
      photo = await photos.pick(gallery: gallery);
    } catch (_) {
      if (mounted) {
        showSnack(
          context,
          gallery
              ? '앨범을 열지 못했어요. 휴대폰 설정에서 사진 접근을 허용해 주세요.'
              : '카메라를 열지 못했어요. 휴대폰 설정에서 카메라를 허용해 주세요.',
        );
      }
      return;
    }
    if (photo == null || !mounted) return;
    setState(() => _busy = true);
    PhotoResult result;
    try {
      result = await ref
          .read(repositoryProvider)
          .photoEaten(await photoBase64(photo));
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, e);
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _photo = photo;
    });
    final picked = await showModalBottomSheet<EatenOption>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EatenSearchSheet(photo: result),
    );
    if (picked != null) _addOption(picked);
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
            description:
                '먹은 메뉴만 골라 주세요. 양은 묻지 않고 1인분으로 쳐요.\n편의점·식당 메뉴도 찾을 수 있어요.',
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _addPhoto,
                    icon: const Icon(Icons.photo_camera_outlined, size: 20),
                    label: Text(_photo == null ? '사진으로 찾기 (구독)' : '다른 사진으로 찾기'),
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
          child: Text(_rows.isEmpty ? '안 먹은 걸로 기록하기' : '이걸로 기록하기'),
        ),
      ),
    );
  }
}

/// 먹은 메뉴 검색 시트: 편의점·가공식품 / 식당·배달 / 집밥 메뉴를 같이 찾아요
class EatenSearchSheet extends ConsumerStatefulWidget {
  const EatenSearchSheet({super.key, this.photo});

  /// 사진으로 찾은 후보 (있으면 검색 전에 보여 줘요)
  final PhotoResult? photo;

  @override
  ConsumerState<EatenSearchSheet> createState() => _EatenSearchSheetState();
}

class _EatenSearchSheetState extends ConsumerState<EatenSearchSheet> {
  late List<EatenOption> _results = widget.photo?.options ?? [];
  Timer? _debounce;
  late bool _searched = widget.photo != null;

  void _search(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (q.trim().isEmpty) return;
      try {
        final r = await ref.read(repositoryProvider).searchEaten(q.trim());
        if (mounted) {
          setState(() {
            _results = r;
            _searched = true;
          });
        }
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
    final groups = <String, List<EatenOption>>{};
    for (final g in eatenGroupNames.keys) {
      final list = [
        for (final r in _results)
          if (r.group == g) r,
      ];
      if (list.isNotEmpty) groups[g] = list;
    }
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          children: [
            if (widget.photo case final p?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  p.names.isEmpty
                      ? '사진에서 음식을 못 찾았어요. 이름으로 찾아 주세요.'
                      : '사진에서 찾았어요: ${p.names.join(', ')} · 오늘 ${p.leftToday}번 남음',
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ),
            TextField(
              autofocus: widget.photo == null,
              decoration: const InputDecoration(
                hintText: '먹은 메뉴 (예: 김밥, 닭가슴살 도시락)',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: _search,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  if (_searched && _results.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        '찾는 메뉴가 없어요. 아래 "직접 입력"으로 적어 주세요.',
                        textAlign: TextAlign.center,
                        style: TossTextStyle.st11(color: AppColors.hint),
                      ),
                    ),
                  for (final e in groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                      child: Text(
                        eatenGroupNames[e.key]!,
                        style: TossTextStyle.st11(
                          color: AppColors.sub,
                          weight: TossFontWeight.semiBold,
                        ),
                      ),
                    ),
                    for (final o in e.value)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        title: Text(o.name),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: MacroLine(o.perServing),
                        ),
                        trailing: o.maker == null
                            ? null
                            : ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 96),
                                child: Text(
                                  o.maker!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TossTextStyle.st12(
                                    color: AppColors.hint,
                                  ),
                                ),
                              ),
                        onTap: () => Navigator.pop(context, o),
                      ),
                  ],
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
