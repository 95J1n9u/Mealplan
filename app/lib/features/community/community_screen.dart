import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/models/community.dart';
import '../../core/time/clock.dart';
import '../../core/ui/blue_header.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../diary/diary_screen.dart';
import 'community_state.dart';
import 'nickname_sheet.dart';
import 'post_actions.dart';

/// 아래 탭 "기록": 위 스위치로 내 기록과 이야기를 오가요
class DiaryTab extends ConsumerWidget {
  const DiaryTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(diaryTalkProvider)
      ? const CommunityScreen()
      : const DiaryScreen();
}

/// 이야기: 게시판(자유·요리 팁·질문)과 동네 맛집
class CommunityScreen extends ConsumerStatefulWidget {
  const CommunityScreen({super.key});

  @override
  ConsumerState<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends ConsumerState<CommunityScreen> {
  final _search = TextEditingController();
  Timer? _typing;
  bool _searching = false;

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _filter({PostKind? kind, String? sido, bool mine = false}) => ref
      .read(postFilterProvider.notifier)
      .set(
        PostFilter(
          kind: kind,
          sido: kind == PostKind.place ? sido : null,
          query: _search.text.trim(),
          mine: mine,
        ),
      );

  void _typed(String _) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      final f = ref.read(postFilterProvider);
      _filter(kind: f.kind, sido: f.sido, mine: f.mine);
    });
  }

  Future<void> _write() async {
    if (!await ensureNickname(context, ref) || !mounted) return;
    final f = ref.read(postFilterProvider);
    final made = await context.push<Post>('/community/write', extra: f.kind);
    if (made == null || !mounted) return;
    ref.invalidate(postListProvider);
  }

  Future<void> _pickSido(PostFilter f) async {
    final sidos = ref.read(communityMemberProvider).value?.sidos ?? const [];
    final picked = await pickSido(context, sidos, f.sido, all: true);
    if (picked == null || !mounted) return;
    _filter(kind: PostKind.place, sido: picked.isEmpty ? null : picked);
  }

  Future<void> _menu(String v) async {
    switch (v) {
      case 'mine':
        _search.clear();
        setState(() => _searching = false);
        _filter(mine: true);
      case 'nickname':
        final m = ref.read(communityMemberProvider).value;
        await showNickname(context, ref, current: m?.nickname);
      case 'blocks':
        await showBlocks(context, ref);
        if (mounted) ref.invalidate(postListProvider);
      case 'rules':
        await showRules(context);
      case 'admin':
        await context.push('/community/admin');
        if (mounted) ref.invalidate(postListProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(postFilterProvider);
    final list = ref.watch(postListProvider);
    final member = ref.watch(communityMemberProvider).value;
    final posts = list.value?.posts ?? const <Post>[];
    return Scaffold(
      backgroundColor: AppColors.page,
      body: Column(
        children: [
          BlueHeader(
            title: '이야기',
            actions: [
              HeaderIconButton(
                icon: _searching ? Icons.search_off : Icons.search,
                tooltip: _searching ? '찾기 닫기' : '글 찾기',
                onPressed: () {
                  setState(() => _searching = !_searching);
                  if (!_searching && _search.text.isNotEmpty) {
                    _search.clear();
                    _typed('');
                  }
                },
              ),
              HeaderIconButton(
                icon: Icons.edit_outlined,
                tooltip: '글쓰기',
                onPressed: _write,
              ),
              PopupMenuButton<String>(
                tooltip: '더 보기',
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: _menu,
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'mine', child: Text('내가 쓴 글')),
                  PopupMenuItem(
                    value: 'nickname',
                    child: Text(member?.nickname == null ? '별명 정하기' : '별명 바꾸기'),
                  ),
                  const PopupMenuItem(value: 'blocks', child: Text('차단한 사람')),
                  const PopupMenuItem(value: 'rules', child: Text('이용 규칙')),
                  if (member?.admin == true)
                    const PopupMenuItem(
                      value: 'admin',
                      child: Text('신고 보기 (운영자)'),
                    ),
                ],
              ),
            ],
            children: [
              const DiarySwitch(),
              if (_searching)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: TextField(
                    controller: _search,
                    autofocus: true,
                    onChanged: _typed,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      hintText: '글, 가게, 동네, 메뉴 이름',
                      fillColor: Colors.white,
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
            ],
          ),
          _Kinds(
            filter: filter,
            onPick: (k) => _filter(kind: k),
            onSido: () => _pickSido(filter),
            onLeaveMine: () => _filter(),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.refresh(postListProvider.future),
              child: switch (list) {
                AsyncError(:final error) when posts.isEmpty => ErrorView(
                  error: error,
                  onRetry: () => ref.invalidate(postListProvider),
                ),
                AsyncLoading() when posts.isEmpty => const Center(
                  child: WakingLoader(),
                ),
                _ when posts.isEmpty => _Empty(filter: filter, onWrite: _write),
                _ => NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.extentAfter < 600) {
                      ref.read(postListProvider.notifier).more().ignore();
                    }
                    return false;
                  },
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(top: 4, bottom: 24),
                    itemCount: posts.length,
                    itemBuilder: (_, i) => PostCard(post: posts[i]),
                  ),
                ),
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 글 종류 칩 한 줄. 동네 맛집을 고르면 지역을 고르는 칩이 붙어요.
class _Kinds extends StatelessWidget {
  const _Kinds({
    required this.filter,
    required this.onPick,
    required this.onSido,
    required this.onLeaveMine,
  });

  final PostFilter filter;
  final ValueChanged<PostKind?> onPick;
  final VoidCallback onSido;
  final VoidCallback onLeaveMine;

  @override
  Widget build(BuildContext context) {
    final chips = filter.mine
        ? [PickChip(label: '내가 쓴 글  ✕', on: true, onTap: onLeaveMine)]
        : [
            PickChip(
              label: '전체',
              on: filter.kind == null,
              offColor: AppColors.surface,
              onTap: () => onPick(null),
            ),
            for (final k in PostKind.values)
              PickChip(
                label: k.label,
                on: filter.kind == k,
                offColor: AppColors.surface,
                onTap: () => onPick(k),
              ),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              for (final (i, c) in chips.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                c,
              ],
            ],
          ),
        ),
        if (filter.kind == PostKind.place)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onSido,
                icon: const Icon(Icons.place_outlined, size: 18),
                label: Text('지역: ${filter.sido ?? '전국'}'),
              ),
            ),
          ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.filter, required this.onWrite});

  final PostFilter filter;
  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    final searched = filter.query.isNotEmpty;
    final (title, text) = switch (filter) {
      _ when searched => ('찾는 글이 없어요', '다른 말로 찾아보세요.'),
      PostFilter(mine: true) => ('아직 쓴 글이 없어요', '오늘 먹은 이야기부터 적어 보세요.'),
      PostFilter(kind: PostKind.place) => (
        '아직 올라온 맛집이 없어요',
        '자주 가는 우리 동네 가게를 첫 번째로 알려 주세요.',
      ),
      _ => ('첫 이야기를 들려주세요', '요리 팁도 좋고, 오늘 뭐 먹었는지도 좋아요.'),
    };
    return EmptyState(
      art: const Mascot(mood: MascotMood.cheer, size: 100),
      title: title,
      description: wrapByWords(text),
      action: searched
          ? null
          : FilledButton(onPressed: onWrite, child: const Text('글쓰기')),
    );
  }
}

/// 목록의 글 하나
class PostCard extends ConsumerWidget {
  const PostCard({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = post;
    final now = ref.watch(clockProvider)();
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      onTap: () => context.push('/community/${p.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PostKindLine(post: p),
          const SizedBox(height: 4),
          Text(
            wrapByWords(p.title),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TossTextStyle.t6(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            wrapByWords(p.body.replaceAll('\n', ' ')),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TossTextStyle.st11(color: AppColors.body),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${p.author} · ${agoText(p.createdAt, now)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TossTextStyle.st12(color: AppColors.hint),
                ),
              ),
              _Count(
                icon: p.liked ? Icons.favorite : Icons.favorite_border,
                color: p.liked ? AppColors.danger : AppColors.hint,
                n: p.likes,
                label: '좋아요',
              ),
              const SizedBox(width: 12),
              _Count(
                icon: Icons.mode_comment_outlined,
                color: AppColors.hint,
                n: p.comments,
                label: '댓글',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "동네 맛집 · 서울 망원동", 가려진 글이면 안내도
class PostKindLine extends StatelessWidget {
  const PostKindLine({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: [post.kind.label, ?post.where].join(' · '),
        children: [
          if (post.hidden)
            const TextSpan(
              text: '  신고로 가려진 글이에요',
              style: TextStyle(color: AppColors.danger),
            ),
        ],
      ),
      style: TossTextStyle.st12(
        color: AppColors.primary,
        weight: TossFontWeight.semiBold,
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({
    required this.icon,
    required this.color,
    required this.n,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final int n;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label $n개',
    excludeSemantics: true,
    child: Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text('$n', style: TossTextStyle.st12(color: AppColors.hint)),
      ],
    ),
  );
}
