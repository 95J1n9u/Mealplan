import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/models/models.dart';
import '../../core/time/clock.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/eaten_rows.dart';
import '../plan/meal_actions.dart';
import '../plan/meal_camera_screen.dart';
import '../plan/meal_photos.dart';
import '../plan/plan_state.dart';

/// 사진을 남길 끼니 하나. 식단표 끼니이거나(meal), 식단표에 없는 끼니(이름만)예요.
class PhotoSlot {
  const PhotoSlot(this.label, [this.meal]);

  final String label;
  final Meal? meal;
}

const _labels = ['아침', '점심', '저녁', '간식'];

/// 식단표에 없는 끼니 이름들. 네 끼가 다 식단표에 있으면 간식이에요.
List<PhotoSlot> extraSlots(PlanDay? day) {
  final meals = day?.meals ?? const <Meal>[];
  final slots = [
    for (final l in _labels)
      if (!meals.any((m) => m.label.contains(l))) PhotoSlot(l),
  ];
  return slots.isEmpty ? const [PhotoSlot('간식')] : slots;
}

/// 지금 시각에 먹었을 끼니
int guessSlot(List<PhotoSlot> slots, DateTime now) {
  final label = switch (now.hour) {
    < 4 => '간식',
    < 11 => '아침',
    < 15 => '점심',
    < 17 => '간식',
    < 21 => '저녁',
    _ => '간식',
  };
  final i = slots.indexWhere((s) => s.label.contains(label));
  return i < 0 ? 0 : i;
}

/// 먹은 메뉴를 식단표에 적어요. [items]가 없으면 식단대로 먹은 거예요. 적었으면 true.
typedef RecordMeal = Future<bool> Function(
  Meal meal,
  List<MealItemInput>? items,
);

/// 식단에 없는 음식을 하루 합계에 더해요. 더한 음식들을 돌려주고, 못 더했으면 null.
typedef RecordExtra = Future<List<ExtraFood>?> Function(
  String label,
  List<MealItemInput> items,
);

/// 먹은 음식 사진 남기기: 찍고 → 끼니를 고르고 → 식단대로 먹었는지, 다르게 먹었으면 무엇을
/// 먹었는지 그 자리에서 적어요. 사진에서 AI로 찾기(구독) 말고는 무료예요.
///
/// 식단표에서는 끼니를 알고 열어요([meal]). [meal]이 없으면 식단에 없는 음식(간식 등)이고,
/// 먹은 음식을 고르면 하루 합계에도 더해요. 저장했으면 true.
Future<bool> addMealPhoto(
  BuildContext context,
  WidgetRef ref, {
  PlanDay? day,
  Meal? meal,
}) async {
  final photo = await openMealCamera(context, ref.read(mealPhotosProvider));
  if (photo == null || !context.mounted) return false;
  final now = ref.read(clockProvider)();
  final view = ref.read(currentPlanProvider).value;
  final date = day?.date ?? DateTime(now.year, now.month, now.day);
  final slots = meal != null ? [PhotoSlot(meal.label, meal)] : extraSlots(day);
  final online = view != null && !view.offline;
  // 아래 탭까지 덮는 화면으로 열어요 (알림이 저장 버튼을 가리지 않게)
  final recorded = await Navigator.of(context, rootNavigator: true).push<bool>(
    MaterialPageRoute(
      builder: (_) => PhotoSaveScreen(
        photo: photo,
        date: date,
        slots: slots,
        initial: guessSlot(slots, now),
        recordExtra: !online || day == null
            ? null
            : (label, items) => addExtraFoods(
                context,
                ref,
                day: day,
                items: items,
                label: label,
              ),
        record: !online
            ? null
            : (m, items) => setMealState(
                context,
                ref,
                planId: view.planIdOfMeal(m.id),
                meal: m,
                state: 'eaten',
                undo: true,
                items: items,
              ),
      ),
    ),
  );
  if (recorded == null) return false;
  if (!recorded && context.mounted) showSnack(context, '식단 기록에 남겼어요.');
  return true;
}

/// 사진을 어느 끼니에 남길지, 무엇을 먹었는지 고르는 화면.
/// 닫힐 때 식단표에도 적었으면 true, 사진만 남겼으면 false를 돌려줘요.
class PhotoSaveScreen extends ConsumerStatefulWidget {
  const PhotoSaveScreen({
    super.key,
    required this.photo,
    required this.date,
    required this.slots,
    this.initial = 0,
    this.record,
    this.recordExtra,
  });

  final XFile photo;
  final DateTime date;
  final List<PhotoSlot> slots;
  final int initial;

  /// 식단표에 적기. 인터넷이 안 되면 null이고, 사진과 메모만 남아요.
  final RecordMeal? record;

  /// 식단에 없는 음식을 하루 합계에 더하기. 식단이 없는 날이거나 인터넷이 안 되면 null
  final RecordExtra? recordExtra;

  @override
  ConsumerState<PhotoSaveScreen> createState() => _PhotoSaveScreenState();
}

class _PhotoSaveScreenState extends ConsumerState<PhotoSaveScreen>
    with EatenRowsPicker {
  final _memo = TextEditingController();
  late int _slot = widget.initial;
  bool _busy = false;

  /// 식단과 다르게 먹어서 메뉴를 고르는 중
  bool _other = false;

  /// 식단표에는 이미 적었어요 (사진 저장만 다시 할 때)
  bool _recorded = false;

  /// 하루 합계에 더한 식단에 없는 음식들
  List<ExtraFood> _extras = const [];

  Meal? get _meal => widget.slots[_slot].meal;
  bool get _canRecord => widget.record != null && _meal != null;

  /// 짜 준 메뉴가 있는 끼니
  bool get _planned => _canRecord && _meal!.items.isNotEmpty;
  bool get _eaten => _meal?.state == 'eaten';

  /// 식단에 없는 음식이고, 하루 합계에 더할 수 있어요
  bool get _extra => widget.recordExtra != null && _meal == null;

  /// 메뉴 고르기를 보여 줘요: 다르게 먹었거나, 짜 준 메뉴가 없는 끼니(먹고 기록), 식단에 없는 음식
  bool get _picking => _extra || _canRecord && (_other || !_planned);

  @override
  String? get eatenLabel => widget.slots[_slot].label;

  @override
  Future<XFile?> photoToRead() async => widget.photo;

  @override
  void dispose() {
    _memo.dispose();
    super.dispose();
  }

  void _choose(int slot, {bool other = false}) => setState(() {
    _slot = slot;
    _other = other;
    rows.clear();
    touched = false;
  });

  /// 다르게 먹었어요: 구독 중이면 방금 찍은 사진에서 바로 찾아요
  Future<void> _different() async {
    _choose(_slot, other: true);
    if (await isPremium() && mounted && _other) await addFromPhoto();
  }

  Future<void> _save() async {
    final slot = widget.slots[_slot];
    final items = _picking && rows.isNotEmpty
        ? [for (final r in rows) r.toInput()]
        : null;
    final record = widget.record;
    var meal = slot.meal;
    setState(() => _busy = true);
    // 짜 준 메뉴 그대로거나 고른 메뉴가 있을 때만 식단표에 적어요
    if (!_recorded &&
        record != null &&
        meal != null &&
        (items != null || (_planned && !_eaten))) {
      _recorded = await record(meal, items);
      if (!mounted) return;
      // 고른 메뉴를 못 적었으면 그대로 두고 다시 눌러 볼 수 있게 해요
      if (!_recorded && items != null) {
        setState(() => _busy = false);
        return;
      }
    }
    if (!_recorded && _extra && items != null) {
      final added = await widget.recordExtra!(slot.label, items);
      if (!mounted) return;
      if (added == null) {
        setState(() => _busy = false);
        return;
      }
      _extras = added;
      _recorded = true;
    }
    if (meal != null) {
      meal = ref.read(currentPlanProvider).value?.meal(meal.id) ?? meal;
    }
    final now = ref.read(clockProvider)();
    final memo = _memo.text.trim();
    final entry = meal != null
        ? MealPhoto.ofMeal(meal, widget.date, now, memo: memo)
        : MealPhoto(
            id: -now.millisecondsSinceEpoch,
            date: widget.date,
            label: slot.label,
            takenAt: now,
            memo: memo,
          ).withExtras(_extras);
    try {
      await ref.read(mealDiaryProvider.notifier).add(entry, widget.photo);
      if (mounted) Navigator.of(context).pop(_recorded);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, '사진을 저장하지 못했어요. 휴대폰 저장 공간을 확인해 주세요.');
    }
  }

  String get _hint {
    final m = _meal;
    if (_extra) return '식단에 없는 음식이에요. 먹은 음식을 고르면 하루 합계에도 더해요.';
    if (m == null) return '지금은 사진과 메모만 남아요.';
    if (widget.record == null) return '인터넷이 안 돼서 지금은 사진과 메모만 남아요.';
    if (m.items.isEmpty) return '먹은 메뉴를 고르는 끼니예요.';
    final names = m.items.map((i) => i.name).join(', ');
    return _eaten ? '$names\n이렇게 먹은 걸로 기록돼 있어요.' : '식단: $names';
  }

  @override
  Widget build(BuildContext context) {
    final hint = _hint;
    final date = '${mdKo(widget.date)} (${weekdayKo(widget.date)})';
    final many = widget.slots.length > 1;
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('식단 기록 남기기'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                // 메뉴를 고를 때는 사진을 낮춰서 고르는 칸이 바로 보이게 해요
                aspectRatio: _picking ? 2 : 4 / 3,
                child: Image.file(
                  File(widget.photo.path),
                  fit: BoxFit.cover,
                  cacheWidth: 1080,
                ),
              ),
            ),
          ),
          SectionCard(
            title: many
                ? '$date 어떤 끼니인가요?'
                : '$date ${widget.slots.single.label}',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (many) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (i, s) in widget.slots.indexed)
                        _Chip(
                          label: s.label,
                          on: i == _slot,
                          onTap: _busy || _recorded || i == _slot
                              ? null
                              : () => _choose(i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  wrapByWords(hint),
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ],
            ),
          ),
          if (_picking) ...[_pickCard(), recentCard(busy: _busy)],
          SectionCard(
            title: '한 줄 메모',
            child: TextField(
              controller: _memo,
              maxLength: 100,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(
                hintText: '예: 오늘은 천천히 먹었어요',
                counterText: '',
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomCta(child: _buttons()),
    );
  }

  /// 무엇을 먹었는지 고르는 카드
  Widget _pickCard() {
    final left = [
      if (_planned)
        for (final i in _meal!.items)
          if (!rows.any((r) => r.name == i.name)) i,
    ];
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              '무엇을 먹었나요?',
              style: TossTextStyle.t5(
                color: AppColors.title,
                weight: TossFontWeight.bold,
              ),
            ),
          ),
          eatenRowsList(
            empty: _planned
                ? '먹은 메뉴를 담아 주세요. 양은 1인분으로 쳐요.'
                : _extra
                ? '음식을 안 담으면 사진만 남아요.'
                : '메뉴를 담으면 식단표에도 같이 기록해요. 안 담으면 사진만 남아요.',
            photoLabel: '이 사진에서 찾기 (구독)',
            busy: _busy,
          ),
          if (left.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '식단 메뉴 중에 먹은 게 있으면 눌러 주세요',
                    style: TossTextStyle.st12(color: AppColors.sub),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final i in left)
                        _Chip(
                          label: '+ ${i.name}',
                          on: false,
                          onTap: _busy
                              ? null
                              : () => addRow(EatenRow.ofItem(i)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buttons() {
    Widget pair(String other, VoidCallback onOther, String main, bool ready) =>
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy || _recorded ? null : onOther,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(other),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: _busy || !ready ? null : _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(main),
              ),
            ),
          ],
        );
    if (_planned && !_other) {
      return pair(
        '다르게 먹었어요',
        _different,
        _eaten ? '사진만 남기기' : '식단대로 먹었어요',
        true,
      );
    }
    if (_planned) {
      return pair('이전으로', () => _choose(_slot), '이걸로 기록하기', rows.isNotEmpty);
    }
    return FilledButton(
      onPressed: _busy ? null : _save,
      child: Text(_picking && rows.isNotEmpty ? '이걸로 기록하기' : '사진 남기기'),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? AppColors.primary : AppColors.fill,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              label,
              style: TossTextStyle.st11(
                color: on ? Colors.white : AppColors.body,
                weight: TossFontWeight.semiBold,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
