import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/meal_photos.dart';
import '../plan/plan_state.dart';
import 'share_card.dart';

/// 기록 한 장 크게 보기. 옆으로 밀면 앞뒤 기록을 볼 수 있어요.
class DiaryPhotoScreen extends ConsumerStatefulWidget {
  const DiaryPhotoScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<DiaryPhotoScreen> createState() => _DiaryPhotoScreenState();
}

class _DiaryPhotoScreenState extends ConsumerState<DiaryPhotoScreen> {
  PageController? _pages;
  late int _id = widget.id;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  Future<void> _editMemo(MealPhoto p) async {
    final memo = await showDialog<String>(
      context: context,
      builder: (_) => _MemoDialog(initial: p.memo),
    );
    if (memo == null) return;
    await ref.read(mealDiaryProvider.notifier).setMemo(p.id, memo);
  }

  Future<void> _delete(MealPhoto p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이 사진을 지울까요?'),
        content: const Text('사진과 메모가 지워져요. 식단표의 먹은 기록은 그대로예요.'),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: dialogActions(
          context: ctx,
          cancel: '취소',
          confirm: '지우기',
          danger: true,
          onConfirm: () => Navigator.pop(ctx, true),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(mealDiaryProvider.notifier).remove(p.id);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final photos = ref.watch(mealDiaryProvider).value ?? const <MealPhoto>[];
    final i = photos.indexWhere((p) => p.id == _id);
    if (i < 0) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('사진을 찾을 수 없어요')),
      );
    }
    final now = photos[i];
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('${mdKo(now.date)} (${weekdayKo(now.date)}) ${now.label}'),
        actions: [
          IconButton(
            tooltip: '사진 지우기',
            icon: const Icon(Icons.delete_outline, color: TossColors.grey500),
            onPressed: () => _delete(now),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: PageView.builder(
        controller: _pages ??= PageController(initialPage: i),
        itemCount: photos.length,
        onPageChanged: (n) => setState(() => _id = photos[n].id),
        itemBuilder: (_, n) => _page(photos[n]),
      ),
      bottomNavigationBar: BottomCta(
        child: FilledButton.icon(
          onPressed: () => showShareSheet(context, now, photos),
          icon: const Icon(Icons.ios_share, size: 20),
          label: const Text('공유하기'),
        ),
      ),
    );
  }

  Widget _page(MealPhoto p) {
    final totals = p.totals;
    // 지금 식단표에 있는 끼니면 여기서 바로 먹은 메뉴를 고칠 수 있어요
    final view = ref.watch(currentPlanProvider).value;
    final editable = view != null && !view.offline && view.meal(p.id) != null;
    return ListView(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: ColoredBox(
            color: AppColors.fill,
            child: Image.file(
              File(p.path),
              fit: BoxFit.cover,
              cacheWidth: 1080,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (p.names.isNotEmpty || editable)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.names.isEmpty ? '아직 메뉴를 안 골랐어요' : p.names.join(', '),
                        style: TossTextStyle.t5(
                          color: p.names.isEmpty
                              ? AppColors.hint
                              : AppColors.title,
                          weight: TossFontWeight.bold,
                        ),
                      ),
                    ),
                    if (editable)
                      TextButton(
                        onPressed: () => context.push('/meal/${p.id}/edit'),
                        child: const Text('메뉴 고치기'),
                      ),
                  ],
                ),
              if (p.names.isNotEmpty) const SizedBox(height: 8),
              if (totals != null) ...[
                MacroLine(totals),
                const SizedBox(height: 16),
              ],
              Material(
                color: AppColors.page,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _editMemo(p),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            p.memo.isEmpty ? '한 줄 메모를 남겨 보세요' : p.memo,
                            style: TossTextStyle.t6(
                              color: p.memo.isEmpty
                                  ? AppColors.hint
                                  : AppColors.body,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: TossColors.grey400,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MemoDialog extends StatefulWidget {
  const _MemoDialog({required this.initial});

  final String initial;

  @override
  State<_MemoDialog> createState() => _MemoDialogState();
}

class _MemoDialogState extends State<_MemoDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('한 줄 메모'),
      content: TextField(
        controller: _text,
        autofocus: true,
        maxLength: 100,
        maxLines: 3,
        minLines: 1,
        decoration: const InputDecoration(counterText: ''),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: dialogActions(
        context: context,
        cancel: '취소',
        confirm: '저장',
        onConfirm: () => Navigator.pop(context, _text.text.trim()),
      ),
    );
  }
}
