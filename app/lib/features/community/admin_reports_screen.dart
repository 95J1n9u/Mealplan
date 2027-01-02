import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/community.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'post_actions.dart';

final _reportsProvider = FutureProvider.autoDispose<List<ReportedItem>>(
  (ref) => ref.watch(repositoryProvider).reportedItems(),
);

/// 운영자: 신고받은 글과 댓글을 보고 숨기거나 괜찮다고 해요
class AdminReportsScreen extends ConsumerWidget {
  const AdminReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(_reportsProvider);
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('신고 보기'),
      ),
      body: switch (items) {
        AsyncData(:final value) when value.isEmpty => const EmptyState(
          emoji: '✨',
          title: '볼 신고가 없어요',
        ),
        AsyncData(:final value) => ListView(
          padding: EdgeInsets.only(top: 8, bottom: bottomGap(context)),
          children: [for (final r in value) _Item(item: r)],
        ),
        AsyncError(:final error) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(_reportsProvider),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Item extends ConsumerWidget {
  const _Item({required this.item});

  final ReportedItem item;

  Future<void> _act(BuildContext context, WidgetRef ref, String action) async {
    if (action == 'suspend' &&
        !await confirmDo(
          context,
          title: '${item.author} 님의 글쓰기를 막을까요?',
          body: '이 글을 숨기고, 이 사람은 앞으로 글과 댓글을 쓸 수 없어요.',
          yes: '막기',
          danger: true,
        )) {
      return;
    }
    try {
      await ref
          .read(repositoryProvider)
          .adminAct(
            action,
            postId: item.commentId == null ? item.postId : null,
            commentId: item.commentId,
          );
      ref.invalidate(_reportsProvider);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final why = [
      for (final e in item.reasons.entries)
        '${reportReasons[e.key] ?? e.key} ${e.value}명',
    ].join(', ');
    return SectionCard(
      onTap: () => context.push('/community/${item.postId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$why${item.hidden ? ' · 지금 가려져 있어요' : ''}',
            style: TossTextStyle.st12(
              color: AppColors.danger,
              weight: TossFontWeight.semiBold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            style: TossTextStyle.t6(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          Text(item.body, style: TossTextStyle.st11(color: AppColors.body)),
          const SizedBox(height: 4),
          Text(item.author, style: TossTextStyle.st12(color: AppColors.hint)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                onPressed: () => _act(context, ref, 'keep'),
                child: const Text('괜찮아요'),
              ),
              if (!item.hidden)
                TextButton(
                  onPressed: () => _act(context, ref, 'hide'),
                  child: const Text('숨기기'),
                ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                onPressed: () => _act(context, ref, 'suspend'),
                child: const Text('글쓰기 막기'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
