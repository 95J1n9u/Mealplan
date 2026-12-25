import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/time/clock.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

import 'package:image_picker/image_picker.dart';

import '../settings/settings_screen.dart' show entitlementsProvider;
import 'meal_actions.dart';
import 'meal_camera_screen.dart';
import 'meal_photos.dart';
import 'photo_review_screen.dart';
import 'plan_state.dart';
import 'recent_meals.dart';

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
  const MealEditScreen({super.key, required this.mealId, this.eatOut = false});

  final int mealId;

  /// 밖에서 먹었어요: 짜 준 메뉴 없이 시작하고, 바로 사진(구독)이나 메뉴 검색을 열어요.
  final bool eatOut;

  @override
  ConsumerState<MealEditScreen> createState() => _MealEditScreenState();
}

class _MealEditScreenState extends ConsumerState<MealEditScreen> {
  final List<_Row> _rows = [];
  bool _ready = false;
  // 메뉴를 직접 넣거나 뺐는지 (아직이면 최근 먹은 것을 골랐을 때 짜 준 메뉴를 비워요)
  bool _touched = false;
  bool _busy = false;
  // 이번에 찍은 사진 (저장하면 이 폰에만 보관해요)
  XFile? _photo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    final meal = widget.eatOut
        ? null
        : ref.read(currentPlanProvider).value?.meal(widget.mealId);
    if (widget.eatOut) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final premium = ref.read(entitlementsProvider).value?.premium ?? false;
        premium ? _addPhoto() : _addDish();
      });
    }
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
    final meal = view.meal(widget.mealId);
    if (_rows.isEmpty && meal != null) {
      if (!await confirmSkip(context, ref, meal)) return;
      if (!mounted) return;
    }
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(repositoryProvider)
          .updateMeal(
            view.planIdOfMeal(widget.mealId),
            widget.mealId,
            state: _rows.isEmpty ? 'skipped' : 'eaten',
            items: _rows.isEmpty ? null : [for (final r in _rows) r.toInput()],
          );
      ref.read(currentPlanProvider.notifier).replaceDay(r.day);
      ref.invalidate(recentMealsProvider);
      await _keepPhoto(r.day);
      if (!mounted) return;
      if (r.replannedFrom != null) {
        await ref.read(currentPlanProvider.notifier).reload();
      }
      if (!mounted) return;
      final lines = [
        replanText(r) ??
            (_rows.isEmpty
                ? '안 먹은 걸로 기록했어요.'
                : widget.eatOut
                ? '밖에서 먹은 것도 잘 기록했어요. 식단대로 못 먹어도 괜찮아요.'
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

  /// 이번에 찍은 사진을 "기록" 탭에 남겨요 (이 휴대폰에만). 못 남겨도 기록은 됐으니 넘어가요.
  Future<void> _keepPhoto(PlanDay day) async {
    final photo = _photo;
    final meal = day.meals.where((m) => m.id == widget.mealId).firstOrNull;
    if (photo == null || meal == null || _rows.isEmpty) return;
    try {
      await ref
          .read(mealDiaryProvider.notifier)
          .add(
            MealPhoto.ofMeal(meal, day.date, ref.read(clockProvider)()),
            photo,
          );
    } catch (_) {}
  }

  Future<void> _addDish() async {
    final picked = await showModalBottomSheet<EatenOption>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EatenSearchSheet(label: _label),
    );
    if (picked == null) return;
    _addOption(picked);
  }

  String? get _label =>
      ref.read(currentPlanProvider).value?.meal(widget.mealId)?.label;

  /// 최근 먹은 끼니를 그대로 담아요.
  void _addRecent(RecentMeal m) => setState(() {
    if (!_touched) _rows.clear();
    _touched = true;
    for (final i in m.items) {
      _rows.add(
        i.dishId != null
            ? _Row.dish(i.name, i.dishId, i.portion, i.perServing)
            : _Row.custom(i.toInput() as CustomItemInput),
      );
    }
  });

  void _addOption(EatenOption picked) {
    setState(() {
      _touched = true;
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

  /// 사진으로 찾기 (구독): 앱 카메라로 찍거나 앨범에서 고르면 AI가 음식 이름만 알아내고, 영양은 서버 DB 값으로 후보를 보여 줘요.
  Future<void> _addPhoto() async {
    final premium = ref.read(entitlementsProvider).value?.premium ?? false;
    if (!premium) {
      await askUpgrade(context, '사진으로 기록하기는 구독에서 쓸 수 있어요', action: '구독 알아보기');
      return;
    }
    // 앱 안 카메라 화면 (갤러리 버튼으로 앨범 사진도 골라요)
    final photo = await openMealCamera(context, ref.read(mealPhotosProvider));
    if (photo == null || !mounted) return;
    final picks = await openPhotoReview(context, photo);
    if (picks == null || !mounted) return;
    setState(() {
      _photo = photo;
      _touched = true;
      for (final p in picks) {
        final o = p.option;
        if (o.dishId != null) {
          _rows.add(_Row.dish(p.label, o.dishId, p.portion, o.perServing));
        } else {
          final t = p.total;
          _rows.add(
            _Row.custom(
              CustomItemInput(
                name: p.label,
                kcal: t.kcal,
                proteinG: t.proteinG,
                carbG: t.carbG,
                fatG: t.fatG,
              ),
            ),
          );
        }
      }
    });
  }

  Future<void> _addCustom() async {
    final c = await showModalBottomSheet<CustomItemInput>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _CustomSheet(),
    );
    if (c == null) return;
    setState(() {
      _touched = true;
      _rows.add(_Row.custom(c));
    });
  }

  @override
  Widget build(BuildContext context) {
    final sum = _sum;
    final label = _label;
    final recent = label == null
        ? const <RecentMeal>[]
        : ref.watch(recentMealsProvider(label)).value ?? const <RecentMeal>[];
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('실제로 먹은 것'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          PageTitle(
            widget.eatOut ? '밖에서 무엇을 먹었나요?' : '무엇을 먹었나요?',
            description: widget.eatOut
                ? '식당·배달·편의점 메뉴도 찾을 수 있어요.\n식단대로 못 먹어도 괜찮아요. 기록만 해 두면 돼요.'
                : '먹은 메뉴만 골라 주세요. 양은 묻지 않고 1인분으로 쳐요.\n편의점·식당 메뉴도 찾을 수 있어요.',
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
                              onPressed: () => setState(() {
                                _touched = true;
                                _rows.remove(r);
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
          if (recent.isNotEmpty)
            SectionCard(
              title: '최근 먹은 것',
              child: RecentMealList(
                meals: recent.take(5).toList(),
                onTap: _busy ? null : _addRecent,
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
  const EatenSearchSheet({super.key, this.photo, this.label});

  /// 지금 적는 끼니 이름 (있으면 찾기 전에 최근 먹은 메뉴를 보여 줘요)
  final String? label;

  /// 사진으로 찾은 후보 (있으면 검색 전에 보여 줘요)
  final PhotoResult? photo;

  @override
  ConsumerState<EatenSearchSheet> createState() => _EatenSearchSheetState();
}

/// 찾을 말: 앞뒤 빈칸과 아직 다 안 친 낱자(감ㅈ → 감)를 빼요
String searchTerm(String q) =>
    q.trim().replaceFirst(RegExp(r'[\u3131-\u318E]+$'), '').trim();

/// 검색 결과 무리 순서: 이름이 꼭 같은 메뉴가 든 무리 먼저, 그다음 집밥·식당·가공식품.
/// (감자조림을 찾으면 집밥 감자조림이, 콜라를 찾으면 제품 콜라가 맨 위예요)
List<String> eatenGroupOrder(List<EatenOption> results, String term) {
  String norm(String s) => s.replaceAll(' ', '').toLowerCase();
  final exact = {
    for (final r in results)
      if (norm(r.name) == norm(term)) r.group,
  };
  return [
    ...eatenGroupNames.keys.where(exact.contains),
    ...eatenGroupNames.keys.where((g) => !exact.contains(g)),
  ];
}

class _EatenSearchSheetState extends ConsumerState<EatenSearchSheet> {
  late List<EatenOption> _results = widget.photo?.options ?? [];
  Timer? _debounce;
  late bool _searched = widget.photo != null;

  /// 마지막으로 찾은(찾는 중인) 말과 차례. 늦게 온 앞 글자의 답이 새 답을 덮지 않게 세요.
  String _asked = '';
  int _seq = 0;
  bool _loading = false;

  void _search(String q, {bool now = false}) {
    _debounce?.cancel();
    final term = searchTerm(q);
    if (term.isEmpty) {
      if (q.trim().isNotEmpty) return; // 첫 낱자(ㄱ)만 친 상태
      // 다 지우면 다시 최근 먹은 메뉴(사진이면 사진에서 찾은 후보)를 보여 줘요
      setState(() {
        _seq++;
        _asked = '';
        _loading = false;
        _results = widget.photo?.options ?? [];
        _searched = widget.photo != null;
      });
      return;
    }
    if (term == _asked) return;
    _debounce = Timer(Duration(milliseconds: now ? 0 : 200), () => _run(term));
  }

  Future<void> _run(String term) async {
    final seq = ++_seq;
    setState(() {
      _asked = term;
      _loading = true;
    });
    try {
      final r = await ref.read(repositoryProvider).searchEaten(term);
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = r;
        _searched = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _asked = '';
        _loading = false;
      });
      showError(context, e);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<EatenOption>>{};
    if (widget.label case final label? when !_searched) {
      final recent = ref.watch(recentMealsProvider(label)).value ?? const [];
      final options = <String, EatenOption>{
        for (final m in recent)
          for (final i in m.items) i.toOption().key: i.toOption(),
      };
      if (options.isNotEmpty) {
        groups['recent'] = options.values.take(10).toList();
      }
    }
    for (final g in eatenGroupOrder(_results, _asked)) {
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
                      : '사진에서 찾았어요: ${p.names.join(', ')}',
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ),
            TextField(
              autofocus: widget.photo == null,
              decoration: const InputDecoration(
                hintText: '먹은 메뉴 (예: 김밥, 닭가슴살 도시락)',
                prefixIcon: Icon(Icons.search),
              ),
              textInputAction: TextInputAction.search,
              onChanged: _search,
              onSubmitted: (q) => _search(q, now: true),
            ),
            SizedBox(
              height: 8,
              child: _loading
                  ? const Align(
                      alignment: Alignment.bottomCenter,
                      child: LinearProgressIndicator(minHeight: 2),
                    )
                  : null,
            ),
            Expanded(
              child: ListView(
                children: [
                  if (_searched && _results.isEmpty && !_loading)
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
                        eatenGroupNames[e.key] ?? '최근 먹은 것',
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
