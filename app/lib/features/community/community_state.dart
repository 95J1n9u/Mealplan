import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/repository.dart';
import '../../core/models/community.dart';

/// 기록 탭에서 지금 보는 쪽: true면 이야기
class DiarySide extends Notifier<bool> {
  @override
  bool build() => false;

  void show(bool talk) => state = talk;
}

final diaryTalkProvider = NotifierProvider<DiarySide, bool>(DiarySide.new);

/// 내 별명 (없으면 nickname이 null)
final communityMemberProvider = FutureProvider.autoDispose<CommunityMember>(
  (ref) => ref.watch(repositoryProvider).communityMember(),
);

class PostFilterNotifier extends Notifier<PostFilter> {
  @override
  PostFilter build() => const PostFilter();

  void set(PostFilter f) => state = f;
}

final postFilterProvider =
    NotifierProvider.autoDispose<PostFilterNotifier, PostFilter>(
      PostFilterNotifier.new,
    );

class PostListState {
  const PostListState(this.posts, this.nextBefore);

  final List<Post> posts;
  final int? nextBefore;
}

/// 고른 것에 맞는 글 목록 (새 글부터, 아래로 내리면 더 불러와요)
class PostList extends AsyncNotifier<PostListState> {
  bool _loading = false;

  @override
  Future<PostListState> build() async {
    final f = ref.watch(postFilterProvider);
    final (posts, next) = await ref.watch(repositoryProvider).posts(f);
    return PostListState(posts, next);
  }

  Future<void> more() async {
    final now = state.value;
    if (_loading || now == null || now.nextBefore == null) return;
    _loading = true;
    final f = ref.read(postFilterProvider);
    try {
      final (posts, next) = await ref
          .read(repositoryProvider)
          .posts(f, before: now.nextBefore);
      // 기다리는 동안 다른 분류를 골랐으면 버려요
      if (!ref.mounted || !identical(ref.read(postFilterProvider), f)) return;
      state = AsyncData(PostListState([...now.posts, ...posts], next));
    } finally {
      _loading = false;
    }
  }

  /// 글 하나가 바뀌었어요 (좋아요·댓글 수·고치기)
  void put(Post p) {
    final now = state.value;
    if (now == null) return;
    state = AsyncData(
      PostListState([
        for (final x in now.posts) x.id == p.id ? p : x,
      ], now.nextBefore),
    );
  }

  void remove(int id) {
    final now = state.value;
    if (now == null) return;
    state = AsyncData(
      PostListState([
        for (final x in now.posts)
          if (x.id != id) x,
      ], now.nextBefore),
    );
  }
}

final postListProvider =
    AsyncNotifierProvider.autoDispose<PostList, PostListState>(PostList.new);

/// 글 하나와 댓글
final postProvider = FutureProvider.autoDispose.family<Post, int>(
  (ref, id) => ref.watch(repositoryProvider).post(id),
);

/// "방금", "5분 전", "3시간 전", "2일 전", "12월 24일"
String agoText(DateTime at, DateTime now) {
  final d = now.difference(at);
  if (d.inMinutes < 1) return '방금';
  if (d.inHours < 1) return '${d.inMinutes}분 전';
  if (d.inDays < 1) return '${d.inHours}시간 전';
  if (d.inDays < 7) return '${d.inDays}일 전';
  final l = at.toLocal();
  final md = '${l.month}월 ${l.day}일';
  return l.year == now.year ? md : '${l.year}년 $md';
}
