import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/time/clock.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'eaten_rows.dart';
import 'meal_actions.dart';
import 'meal_camera_screen.dart';
import 'meal_photos.dart';
import 'plan_state.dart';
import 'recent_meals.dart';

/// 8. 먹은 걸로 고치기: 메뉴 검색 또는 직접 입력, 양 조절, 바뀐 내용 안내
class MealEditScreen extends ConsumerStatefulWidget {
  const MealEditScreen({
    super.key,
    required this.mealId,
    this.eatOut = false,
    this.picked,
  });

  final int mealId;

  /// 밖에서 먹었어요: 짜 준 메뉴 없이 시작하고, 바로 사진(구독)이나 메뉴 검색을 열어요.
  final bool eatOut;

  /// 외식 메뉴 룰렛에서 고른 메뉴. 있으면 검색을 열지 않고 이 메뉴부터 담아 둬요.
  final EatenOption? picked;

  @override
  ConsumerState<MealEditScreen> createState() => _MealEditScreenState();
}

class _MealEditScreenState extends ConsumerState<MealEditScreen>
    with EatenRowsPicker {
  bool _ready = false;
  bool _busy = false;
  // 이번에 찍은 사진 (저장하면 이 폰에만 보관해요)
  XFile? _photo;
  // 기록 탭에 남겨 둔 이 끼니의 사진으로 이미 찾았는지
  bool _savedRead = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    final meal = widget.eatOut
        ? null
        : ref.read(currentPlanProvider).value?.meal(widget.mealId);
    if (widget.picked case final o?) {
      rows.add(EatenRow.ofOption(o));
      touched = true;
    } else if (widget.eatOut) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final premium = await isPremium();
        if (mounted) await (premium ? addFromPhoto() : addDish());
      });
    }
    if (meal != null) rows.addAll(meal.items.map(EatenRow.ofItem));
    _ready = true;
  }

  Future<void> _save() async {
    final view = ref.read(currentPlanProvider).value;
    if (view == null) return;
    final meal = view.meal(widget.mealId);
    if (rows.isEmpty && meal != null) {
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
            state: rows.isEmpty ? 'skipped' : 'eaten',
            items: rows.isEmpty ? null : [for (final r in rows) r.toInput()],
          );
      ref.read(currentPlanProvider.notifier).replaceDay(r.day);
      ref.invalidate(recentMealsProvider);
      await _keepPhoto(r.day);
      if (!mounted) return;
      if (r.replannedFrom != null) {
        await ref.read(currentPlanProvider.notifier).reload();
      }
      if (!mounted) return;
      final text =
          replanText(r) ??
          (rows.isEmpty
              ? '안 먹은 걸로 기록했어요.'
              : widget.eatOut
              ? '밖에서 먹은 것도 잘 기록했어요.'
              : '먹은 걸로 기록했어요.');
      // 기록할 때마다 확인을 누르지 않게 아래 알림으로만 알려요.
      // 내일 도시락이 없어지는 것처럼 꼭 봐야 하는 것만 창으로 보여 줘요.
      if (r.lunchboxGone) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('내일 도시락이 없어졌어요'),
            content: Text(text),
            actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            actions: [
              FilledButton(onPressed: () => ctx.pop(), child: const Text('확인')),
            ],
          ),
        );
      } else {
        showSnack(context, text);
      }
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
    if (photo == null || meal == null || rows.isEmpty) return;
    try {
      await ref
          .read(mealDiaryProvider.notifier)
          .add(
            MealPhoto.ofMeal(meal, day.date, ref.read(clockProvider)()),
            photo,
          );
    } catch (_) {}
  }

  @override
  String? get eatenLabel =>
      ref.read(currentPlanProvider).value?.meal(widget.mealId)?.label;

  /// 이 끼니에 남겨 둔 사진. 이미 써 봤으면 null (새로 찍어요)
  String? get _savedPhoto => _savedRead || _photo != null
      ? null
      : ref.read(mealPhotoProvider(widget.mealId))?.path;

  @override
  Future<XFile?> photoToRead() async {
    if (_savedPhoto case final path?) {
      setState(() => _savedRead = true);
      return XFile(path);
    }
    // 앱 안 카메라 화면 (갤러리 버튼으로 앨범 사진도 골라요)
    final photo = await openMealCamera(context, ref.read(mealPhotosProvider));
    if (photo != null) _shot = photo;
    return photo;
  }

  /// 방금 찍은 사진. 음식을 담았을 때만 기록에 남겨요
  XFile? _shot;

  @override
  Future<bool> addFromPhoto() async {
    _shot = null;
    final added = await super.addFromPhoto();
    if (added && mounted && _shot != null) setState(() => _photo = _shot);
    return added;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(mealPhotoProvider(widget.mealId));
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
            child: eatenRowsList(
              empty: '아직 메뉴가 없어요. 이대로 저장하면 안 먹은 끼니가 돼요.',
              busy: _busy,
              photoLabel: _savedPhoto != null
                  ? '남긴 사진으로 찾기 (구독)'
                  : _photo == null && !_savedRead
                  ? '사진으로 찾기 (구독)'
                  : '다른 사진으로 찾기',
            ),
          ),
          recentCard(busy: _busy),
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
                    child: MacroLine(eatenSum),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        // 아무것도 안 골랐을 때 큰 파란 버튼을 무심코 눌러 안 먹은 걸로 적지 않게 해요
        child: rows.isEmpty
            ? OutlinedButton(
                onPressed: _busy ? null : _save,
                child: const Text('안 먹은 걸로 기록하기'),
              )
            : FilledButton(
                onPressed: _busy ? null : _save,
                child: const Text('이걸로 기록하기'),
              ),
      ),
    );
  }
}
