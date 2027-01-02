import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/community.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

/// 지역(시·도) 고르기. 전국을 고르면 빈 글자, 그냥 닫으면 null.
Future<String?> pickSido(
  BuildContext context,
  List<String> sidos,
  String? now, {
  bool all = false,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (ctx) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '어느 지역인가요?',
            style: TossTextStyle.t4(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (all)
                PickChip(
                  label: '전국',
                  on: now == null,
                  onTap: () => Navigator.of(ctx).pop(''),
                ),
              for (final s in sidos)
                PickChip(
                  label: s,
                  on: s == now,
                  onTap: () => Navigator.of(ctx).pop(s),
                ),
            ],
          ),
        ],
      ),
    ),
  ),
);

/// 신고하는 까닭을 고르고 보내요. 보냈으면 true.
Future<bool> reportPost(
  BuildContext context,
  WidgetRef ref, {
  int? postId,
  int? commentId,
}) async {
  final reason = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '어떤 점이 문제인가요?',
                style: TossTextStyle.t4(
                  color: AppColors.title,
                  weight: TossFontWeight.bold,
                ),
              ),
            ),
            for (final MapEntry(:key, :value) in reportReasons.entries)
              ListTile(
                title: Text(
                  value,
                  style: TossTextStyle.t6(color: AppColors.body),
                ),
                onTap: () => Navigator.of(ctx).pop(key),
              ),
          ],
        ),
      ),
    ),
  );
  if (reason == null || !context.mounted) return false;
  try {
    await ref
        .read(repositoryProvider)
        .reportCommunity(postId: postId, commentId: commentId, reason: reason);
    if (context.mounted) showSnack(context, '신고했어요. 이제 내 화면에는 안 보여요.');
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

/// 되돌리기 어려운 일을 하기 전에 한 번 물어봐요
Future<bool> confirmDo(
  BuildContext context, {
  required String title,
  String? body,
  required String yes,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      title: Text(wrapByWords(title)),
      content: body == null ? null : Text(wrapByWords(body)),
      actions: dialogActions(
        context: ctx,
        cancel: '닫기',
        confirm: yes,
        danger: danger,
        onConfirm: () => Navigator.of(ctx).pop(true),
      ),
    ),
  );
  return ok == true;
}

/// 차단한 사람 목록과 풀기
Future<void> showBlocks(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(repositoryProvider);
  final List<String> names;
  try {
    names = await repo.communityBlocks();
  } catch (e) {
    if (context.mounted) showError(context, e);
    return;
  }
  if (!context.mounted) return;
  if (names.isEmpty) {
    showSnack(context, '차단한 사람이 없어요.');
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => StatefulBuilder(
      builder: (ctx, setState) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                names.isEmpty ? '차단한 사람이 없어요' : '차단한 사람',
                style: TossTextStyle.t4(
                  color: AppColors.title,
                  weight: TossFontWeight.bold,
                ),
              ),
            ),
            for (final n in [...names])
              ListTile(
                title: Text(n, style: TossTextStyle.t6(color: AppColors.body)),
                trailing: TextButton(
                  onPressed: () async {
                    try {
                      await repo.unblockAuthor(n);
                      if (ctx.mounted) setState(() => names.remove(n));
                    } catch (e) {
                      if (ctx.mounted) showError(ctx, e);
                    }
                  },
                  child: const Text('차단 풀기'),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
