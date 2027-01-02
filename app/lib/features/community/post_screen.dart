import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/repository.dart';
import '../../core/models/community.dart';
import '../../core/time/clock.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'community_screen.dart';
import 'community_state.dart';
import 'nickname_sheet.dart';
import 'post_actions.dart';

/// 글 하나와 댓글
class PostScreen extends ConsumerStatefulWidget {
  const PostScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends ConsumerState<PostScreen> {
  final _comment = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Repository get _repo => ref.read(repositoryProvider);

  /// 서버 일을 하나 하고, 안 되면 까닭을 알려 줘요
  Future<bool> _run(Future<void> Function() work) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await work();
      return true;
    } catch (e) {
      if (mounted) showError(context, e);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 목록 화면의 숫자도 맞춰 둬요
  Future<void> _reload() async {
    final p = await ref.refresh(postProvider(widget.id).future);
    if (mounted) ref.read(postListProvider.notifier).put(p);
  }

  Future<void> _like(Post p) => _run(() async {
    await _repo.likePost(p.id, !p.liked);
    await _reload();
  });

  Future<void> _send() async {
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    if (!await ensureNickname(context, ref) || !mounted) return;
    final ok = await _run(() async {
      await _repo.addComment(widget.id, text);
      await _reload();
    });
    if (!ok || !mounted) return;
    _comment.clear();
    FocusScope.of(context).unfocus();
  }

  void _gone() {
    ref.read(postListProvider.notifier).remove(widget.id);
    context.pop();
  }

  Future<void> _postMenu(String v, Post p) async {
    switch (v) {
      case 'edit':
        final made = await context.push<Post>('/community/write', extra: p);
        if (made != null && mounted) await _run(_reload);
      case 'delete':
        if (!await confirmDo(
          context,
          title: '이 글을 지울까요?',
          body: '댓글도 함께 지워지고 되돌릴 수 없어요.',
          yes: '지우기',
          danger: true,
        )) {
          return;
        }
        if (await _run(() => _repo.deletePost(p.id)) && mounted) _gone();
      case 'report':
        if (await reportPost(context, ref, postId: p.id) && mounted) _gone();
      case 'block':
        if (!await _confirmBlock(p.author)) return;
        if (await _run(() => _repo.blockAuthor(postId: p.id)) && mounted) {
          ref.invalidate(postListProvider);
          context.pop();
        }
      case 'hide':
        await _run(() async {
          await _repo.adminAct('hide', postId: p.id);
          await _reload();
        });
    }
  }

  Future<bool> _confirmBlock(String name) => confirmDo(
    context,
    title: '$name 님을 차단할까요?',
    body: '이 사람의 글과 댓글이 안 보여요. 이야기 화면의 더 보기에서 풀 수 있어요.',
    yes: '차단하기',
    danger: true,
  );

  Future<void> _commentMenu(String v, PostComment c) async {
    switch (v) {
      case 'delete':
        await _run(() async {
          await _repo.deleteComment(c.id);
          await _reload();
        });
      case 'report':
        if (await reportPost(context, ref, commentId: c.id)) {
          await _run(_reload);
        }
      case 'block':
        if (!await _confirmBlock(c.author)) return;
        await _run(() async {
          await _repo.blockAuthor(commentId: c.id);
          ref.invalidate(postListProvider);
          ref.invalidate(postProvider(widget.id));
        });
      case 'hide':
        await _run(() async {
          await _repo.adminAct('hide', commentId: c.id);
          await _reload();
        });
    }
  }

  /// 네이버 지도에서 가게 이름과 동네로 찾아요 (가게 이름 말고는 아무것도 안 보내요)
  Future<void> _map(Post p) async {
    final words = [p.sido, p.area, p.title].whereType<String>().join(' ');
    var ok = false;
    try {
      ok = await launchUrl(
        Uri.https('map.naver.com', '/p/search/$words'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (!ok && mounted) showSnack(context, '지도를 열지 못했어요.');
  }

  @override
  Widget build(BuildContext context) {
    final post = ref.watch(postProvider(widget.id));
    final admin = ref.watch(communityMemberProvider).value?.admin ?? false;
    final p = post.value;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text(p?.kind.label ?? '이야기'),
        actions: [
          if (p != null)
            PopupMenuButton<String>(
              tooltip: '더 보기',
              onSelected: (v) => _postMenu(v, p),
              itemBuilder: (_) => [
                if (p.mine) ...const [
                  PopupMenuItem(value: 'edit', child: Text('고치기')),
                  PopupMenuItem(value: 'delete', child: Text('지우기')),
                ] else ...[
                  const PopupMenuItem(value: 'report', child: Text('신고하기')),
                  const PopupMenuItem(
                    value: 'block',
                    child: Text('이 사람 글 안 보기'),
                  ),
                  if (admin && !p.hidden)
                    const PopupMenuItem(
                      value: 'hide',
                      child: Text('숨기기 (운영자)'),
                    ),
                ],
              ],
            ),
        ],
      ),
      body: switch (post) {
        AsyncError(:final error) when p == null => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(postProvider(widget.id)),
        ),
        _ when p == null => const Center(child: WakingLoader()),
        _ => RefreshIndicator(onRefresh: _reload, child: _body(p, admin)),
      },
      bottomNavigationBar: p == null ? null : _writeBar(),
    );
  }

  Widget _body(Post p, bool admin) {
    final now = ref.watch(clockProvider)();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        PostKindLine(post: p),
        const SizedBox(height: 6),
        Text(
          wrapByWords(p.title),
          style: TossTextStyle.t3(
            color: AppColors.title,
            weight: TossFontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          [p.author, agoText(p.createdAt, now), if (p.edited) '고침'].join(' · '),
          style: TossTextStyle.st12(color: AppColors.hint),
        ),
        const SizedBox(height: 18),
        if (p.menu case final menu?) ...[
          Text(
            '추천 메뉴: $menu',
            style: TossTextStyle.t6(
              color: AppColors.title,
              weight: TossFontWeight.semiBold,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          wrapByWords(p.body),
          style: TossTextStyle.t6(color: AppColors.body),
        ),
        if (p.kind == PostKind.place) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _map(p),
            icon: const Icon(Icons.map_outlined, size: 20),
            label: const Text('지도에서 찾기'),
          ),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _busy ? null : () => _like(p),
            style: TextButton.styleFrom(
              foregroundColor: p.liked ? AppColors.danger : AppColors.sub,
            ),
            icon: Icon(
              p.liked ? Icons.favorite : Icons.favorite_border,
              size: 20,
            ),
            label: Text('좋아요 ${p.likes}'),
          ),
        ),
        const Divider(height: 24, color: AppColors.line),
        Text(
          '댓글 ${p.comments}',
          style: TossTextStyle.t6(
            color: AppColors.title,
            weight: TossFontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        if (p.commentList.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              '첫 댓글을 남겨 보세요.',
              style: TossTextStyle.st11(color: AppColors.hint),
            ),
          ),
        for (final c in p.commentList) _commentRow(c, admin, now),
      ],
    );
  }

  Widget _commentRow(PostComment c, bool admin, DateTime now) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    text: c.author,
                    style: TossTextStyle.st11(
                      color: AppColors.title,
                      weight: TossFontWeight.semiBold,
                    ),
                    children: [
                      TextSpan(
                        text: [
                          if (c.byAuthor) '글쓴이',
                          agoText(c.createdAt, now),
                          if (c.hidden) '신고로 가려졌어요',
                        ].map((s) => '  $s').join(),
                        style: TossTextStyle.st12(color: AppColors.hint),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  wrapByWords(c.body),
                  style: TossTextStyle.t6(color: AppColors.body),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: '댓글 더 보기',
            icon: const Icon(Icons.more_horiz, color: AppColors.hint, size: 20),
            onSelected: (v) => _commentMenu(v, c),
            itemBuilder: (_) => [
              if (c.mine)
                const PopupMenuItem(value: 'delete', child: Text('지우기'))
              else ...[
                const PopupMenuItem(value: 'report', child: Text('신고하기')),
                const PopupMenuItem(value: 'block', child: Text('이 사람 글 안 보기')),
                if (admin && !c.hidden)
                  const PopupMenuItem(value: 'hide', child: Text('숨기기 (운영자)')),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _writeBar() {
    return Container(
      color: AppColors.surface,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _comment,
                minLines: 1,
                maxLines: 4,
                maxLength: 300,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: '댓글 쓰기',
                  counterText: '',
                ),
              ),
            ),
            IconButton(
              tooltip: '댓글 올리기',
              color: AppColors.primary,
              onPressed: _busy || _comment.text.trim().isEmpty ? null : _send,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}
