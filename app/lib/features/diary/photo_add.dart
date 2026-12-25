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

/// 그날 고를 수 있는 끼니: 식단표 끼니 먼저, 없는 끼니 이름은 뒤에
List<PhotoSlot> photoSlots(PlanDay? day) {
  final meals = day?.meals ?? const <Meal>[];
  return [
    for (final m in meals) PhotoSlot(m.label, m),
    for (final l in _labels)
      if (!meals.any((m) => m.label.contains(l))) PhotoSlot(l),
  ];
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

/// 먹은 음식 사진 남기기: 찍고 → 끼니와 한 줄 메모 → 저장. AI를 쓰지 않아서 무료예요.
///
/// [meal]을 주면 그 끼니에 남겨요. 아직 기록하지 않은 끼니면 "먹었어요"도 같이 기록해요.
/// 저장했으면 true.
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
  final target =
      day ??
      view?.plan.days
          .where((d) => DateUtils.isSameDay(d.date, date))
          .firstOrNull;
  final slots = meal != null
      ? [PhotoSlot(meal.label, meal)]
      : photoSlots(target);
  final saved = await Navigator.of(context).push<PhotoSlot>(
    MaterialPageRoute(
      builder: (_) => PhotoSaveScreen(
        photo: photo,
        date: date,
        slots: slots,
        initial: guessSlot(slots, now),
      ),
    ),
  );
  if (saved == null || !context.mounted) return false;
  final m = saved.meal;
  final open = m != null && (m.state == 'planned' || m.state == 'locked');
  if (open && view != null && !(view.offline)) {
    await setMealState(
      context,
      ref,
      planId: view.planIdOfMeal(m.id),
      meal: m,
      state: 'eaten',
      undo: true,
    );
  } else {
    showSnack(context, '식단 기록에 남겼어요.');
  }
  return true;
}

class PhotoSaveScreen extends ConsumerStatefulWidget {
  const PhotoSaveScreen({
    super.key,
    required this.photo,
    required this.date,
    required this.slots,
    this.initial = 0,
  });

  final XFile photo;
  final DateTime date;
  final List<PhotoSlot> slots;
  final int initial;

  @override
  ConsumerState<PhotoSaveScreen> createState() => _PhotoSaveScreenState();
}

class _PhotoSaveScreenState extends ConsumerState<PhotoSaveScreen> {
  final _memo = TextEditingController();
  late int _slot = widget.initial;
  bool _busy = false;

  @override
  void dispose() {
    _memo.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final slot = widget.slots[_slot];
    final now = ref.read(clockProvider)();
    final memo = _memo.text.trim();
    final meal = slot.meal;
    final entry = meal != null
        ? MealPhoto.ofMeal(meal, widget.date, now, memo: memo)
        : MealPhoto(
            id: -now.millisecondsSinceEpoch,
            date: widget.date,
            label: slot.label,
            takenAt: now,
            memo: memo,
          );
    try {
      await ref.read(mealDiaryProvider.notifier).add(entry, widget.photo);
      if (mounted) Navigator.of(context).pop(slot);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, '사진을 저장하지 못했어요. 휴대폰 저장 공간을 확인해 주세요.');
    }
  }

  String _hint(PhotoSlot s) {
    final m = s.meal;
    if (m == null) return '식단표에 없는 끼니라 사진과 메모만 남아요.';
    if (m.items.isEmpty) return '메뉴는 식단표에서 고를 수 있어요. 고르면 이 사진에도 같이 적혀요.';
    final names = m.items.map((i) => i.name).join(', ');
    return m.state == 'eaten'
        ? names
        : '$names\n이대로 먹은 걸로 같이 기록해요. 다르게 먹었으면 식단표에서 고쳐 주세요.';
  }

  @override
  Widget build(BuildContext context) {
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
                aspectRatio: 1,
                child: Image.file(
                  File(widget.photo.path),
                  fit: BoxFit.cover,
                  cacheWidth: 1080,
                ),
              ),
            ),
          ),
          SectionCard(
            title: '${mdKo(widget.date)} (${weekdayKo(widget.date)}) 어떤 끼니인가요?',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (i, s) in widget.slots.indexed)
                      _Chip(
                        label: s.label,
                        on: i == _slot,
                        onTap: () => setState(() => _slot = i),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  wrapByWords(_hint(widget.slots[_slot])),
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ],
            ),
          ),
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
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text('남기기'),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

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
