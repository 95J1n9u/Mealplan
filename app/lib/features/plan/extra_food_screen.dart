import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/models/models.dart';
import '../../core/time/clock.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'eaten_rows.dart';
import 'meal_actions.dart';
import 'meal_camera_screen.dart';
import 'meal_photos.dart';

/// 식단에 없는 음식(간식·야식·음료 등)을 그날 먹은 것에 더하는 화면을 열어요.
Future<void> openExtraFood(BuildContext context, PlanDay day) =>
    // 아래 탭까지 덮는 화면으로 열어요 (알림이 저장 버튼을 가리지 않게)
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => ExtraFoodScreen(day: day)));

class ExtraFoodScreen extends ConsumerStatefulWidget {
  const ExtraFoodScreen({super.key, required this.day});

  final PlanDay day;

  @override
  ConsumerState<ExtraFoodScreen> createState() => _ExtraFoodScreenState();
}

class _ExtraFoodScreenState extends ConsumerState<ExtraFoodScreen>
    with EatenRowsPicker {
  bool _busy = false;

  /// 음식을 찾은 사진. 더할 때 기록 탭에도 남겨요 (이 휴대폰에만)
  XFile? _photo;
  XFile? _shot;

  @override
  String get eatenLabel => extraFoodLabel;

  @override
  Future<XFile?> photoToRead() async =>
      _shot = await openMealCamera(context, ref.read(mealPhotosProvider));

  @override
  Future<bool> addFromPhoto() async {
    _shot = null;
    final added = await super.addFromPhoto();
    if (added && mounted && _shot != null) setState(() => _photo = _shot);
    return added;
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final added = await addExtraFoods(
      context,
      ref,
      day: widget.day,
      items: [for (final r in rows) r.toInput()],
    );
    if (!mounted) return;
    if (added == null) {
      setState(() => _busy = false);
      return;
    }
    if (_photo case final photo?) {
      final now = ref.read(clockProvider)();
      try {
        await ref
            .read(mealDiaryProvider.notifier)
            .add(
              MealPhoto(
                id: -now.millisecondsSinceEpoch,
                date: widget.day.date,
                label: extraFoodLabel,
                takenAt: now,
              ).withExtras(added),
              photo,
            );
      } catch (_) {
        // 사진을 못 남겨도 먹은 음식은 적었으니 넘어가요
      }
      if (!mounted) return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final date = widget.day.date;
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('먹은 음식 더하기'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          PageTitle(
            '식단 말고 무엇을 더 먹었나요?',
            description:
                '간식·야식·음료를 넣으면 ${mdKo(date)} (${weekdayKo(date)}) 합계에 더해요.\n'
                '식단 메뉴는 바뀌지 않아요.',
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          ),
          SectionCard(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
            child: eatenRowsList(
              empty: '먹은 음식을 담아 주세요. 양은 1인분으로 쳐요.',
              busy: _busy,
              photoLabel: _photo == null ? '사진으로 찾기 (구독)' : '다른 사진으로 찾기',
            ),
          ),
          recentCard(busy: _busy),
          if (rows.length > 1)
            SectionCard(
              child: Row(
                children: [
                  Text(
                    '더하는 합계',
                    style: TossTextStyle.t6(
                      color: AppColors.title,
                      weight: TossFontWeight.semiBold,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: MacroLine(eatenSum),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: _busy || rows.isEmpty ? null : _save,
          child: const Text('하루 합계에 더하기'),
        ),
      ),
    );
  }
}
