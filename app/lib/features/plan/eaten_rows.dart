import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/models/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../settings/settings_screen.dart' show entitlementsProvider;
import 'eaten_search.dart';
import 'photo_review_screen.dart';
import 'recent_meals.dart';

/// 먹은 메뉴 한 줄: 카탈로그 메뉴 또는 직접 입력(편의점·식당 메뉴 포함)
class EatenRow {
  EatenRow.dish(this.name, this.dishId, this.portion, this.per) : custom = null;

  EatenRow.custom(CustomItemInput c)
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

  /// 끼니에 이미 있는 메뉴
  factory EatenRow.ofItem(PlanItem i) {
    if (i.isCustom) return EatenRow.custom(i.toInput() as CustomItemInput);
    final p = i.portion <= 0 ? 1.0 : i.portion;
    return EatenRow.dish(
      i.name,
      i.dishId,
      i.portion,
      Nutrition(
        kcal: i.nutrition.kcal / p,
        proteinG: i.nutrition.proteinG / p,
        carbG: i.nutrition.carbG / p,
        fatG: i.nutrition.fatG / p,
      ),
    );
  }

  /// 검색해서 고른 메뉴
  factory EatenRow.ofOption(EatenOption o) {
    if (o.dishId != null) {
      return EatenRow.dish(o.name, o.dishId, 1, o.perServing);
    }
    return EatenRow._food(
      o.maker == null ? o.name : '${o.name} (${o.maker})',
      o.perServing,
    );
  }

  /// 최근 먹은 메뉴
  factory EatenRow.ofRecent(RecentItem i) => i.dishId != null
      ? EatenRow.dish(i.name, i.dishId, i.portion, i.perServing)
      : EatenRow.custom(i.toInput() as CustomItemInput);

  /// 사진에서 찾은 음식
  factory EatenRow.ofPick(PhotoPick p) => p.option.dishId != null
      ? EatenRow.dish(p.label, p.option.dishId, p.portion, p.option.perServing)
      : EatenRow._food(p.label, p.total);

  factory EatenRow._food(String name, Nutrition n) => EatenRow.custom(
    CustomItemInput(
      name: name,
      kcal: n.kcal,
      proteinG: n.proteinG,
      carbG: n.carbG,
      fatG: n.fatG,
    ),
  );

  final String name;
  final int? dishId;
  final double portion;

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

/// 먹은 메뉴 고르기: 검색, 직접 입력, 사진(구독), 최근 먹은 것.
/// "실제로 먹은 것" 화면과 사진 남기기 화면이 같이 써요.
mixin EatenRowsPicker<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final List<EatenRow> rows = [];

  /// 메뉴를 직접 넣거나 뺐는지 (아직이면 사진·최근 먹은 것을 골랐을 때 짜 준 메뉴를 비워요)
  bool touched = false;

  /// 지금 적는 끼니 이름 (최근 먹은 것을 찾아요)
  String? get eatenLabel;

  /// 음식을 찾을 사진. 고르지 않으면 null
  Future<XFile?> photoToRead();

  Nutrition get eatenSum {
    var k = 0.0, p = 0.0, c = 0.0, f = 0.0;
    for (final r in rows) {
      final t = r.total;
      k += t.kcal;
      p += t.proteinG;
      c += t.carbG;
      f += t.fatG;
    }
    return Nutrition(kcal: k, proteinG: p, carbG: c, fatG: f);
  }

  void addRow(EatenRow r) => setState(() {
    touched = true;
    rows.add(r);
  });

  /// 한 끼를 통째로 담아요 (최근 먹은 끼니, 사진에서 찾은 음식)
  void _addMeal(Iterable<EatenRow> meal) => setState(() {
    if (!touched) rows.clear();
    touched = true;
    rows.addAll(meal);
  });

  Future<void> addDish() async {
    final picked = await showModalBottomSheet<EatenOption>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EatenSearchSheet(label: eatenLabel),
    );
    if (picked != null && mounted) addRow(EatenRow.ofOption(picked));
  }

  Future<void> addCustom() async {
    final c = await showModalBottomSheet<CustomItemInput>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _CustomSheet(),
    );
    if (c != null && mounted) addRow(EatenRow.custom(c));
  }

  /// 구독 중인지. 확인하지 못하면 아닌 걸로 봐요.
  Future<bool> isPremium() async {
    try {
      return (await ref.read(entitlementsProvider.future)).premium;
    } catch (_) {
      return false;
    }
  }

  /// 사진으로 찾기 (구독): AI가 음식 이름만 알아내고, 영양은 서버 DB 값으로 후보를 보여 줘요.
  /// 담았으면 true.
  Future<bool> addFromPhoto() async {
    final premium = await isPremium();
    if (!mounted) return false;
    if (!premium) {
      await askUpgrade(context, '사진으로 기록하기는 구독에서 쓸 수 있어요', action: '구독 알아보기');
      return false;
    }
    final photo = await photoToRead();
    if (photo == null || !mounted) return false;
    final picks = await openPhotoReview(context, photo);
    if (picks == null || !mounted) return false;
    _addMeal(picks.map(EatenRow.ofPick));
    return true;
  }

  /// 담은 메뉴와 담는 버튼들. [photoLabel]이 없으면 사진 버튼을 안 보여 줘요.
  Widget eatenRowsList({
    required String empty,
    String? photoLabel,
    bool busy = false,
  }) {
    ref.watch(entitlementsProvider); // 사진 버튼을 누르기 전에 구독 여부를 받아 둬요
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Text(
              empty,
              style: TossTextStyle.st11(color: AppColors.hint),
            ),
          ),
        for (final r in rows) ...[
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
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              touched = true;
                              rows.remove(r);
                            }),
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
                  onPressed: busy ? null : addDish,
                  icon: const Icon(Icons.search, size: 20),
                  label: const Text('메뉴 검색'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : addCustom,
                  icon: const Icon(Icons.edit_note, size: 20),
                  label: const Text('직접 입력'),
                ),
              ),
            ],
          ),
        ),
        if (photoLabel != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: OutlinedButton.icon(
              onPressed: busy ? null : addFromPhoto,
              icon: const Icon(Icons.photo_camera_outlined, size: 20),
              label: Text(photoLabel),
            ),
          ),
      ],
    );
  }

  /// 최근 먹은 것 카드. 없으면 빈칸
  Widget recentCard({bool busy = false}) {
    final label = eatenLabel;
    final recent = label == null
        ? const <RecentMeal>[]
        : ref.watch(recentMealsProvider(label)).value ?? const <RecentMeal>[];
    if (recent.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: '최근 먹은 것',
      child: RecentMealList(
        meals: recent.take(5).toList(),
        onTap: busy ? null : (m) => _addMeal(m.items.map(EatenRow.ofRecent)),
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
        bottomGap(context, 20) + MediaQuery.viewInsetsOf(context).bottom,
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
