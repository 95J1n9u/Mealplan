import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 토스 스타일 포스트
///
/// 게시물, 피드, 카드 형태의 콘텐츠를 표시하는 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossPost(
///   author: TossPostAuthor(
///     name: '토스',
///     avatar: NetworkImage('...'),
///   ),
///   content: '새로운 기능이 출시되었어요!',
///   createdAt: DateTime.now(),
/// )
/// ```
class TossPost extends StatelessWidget {
  const TossPost({
    super.key,
    this.author,
    required this.content,
    this.images,
    this.createdAt,
    this.likes,
    this.comments,
    this.shares,
    this.isLiked = false,
    this.onLike,
    this.onComment,
    this.onShare,
    this.onAuthorTap,
    this.onTap,
    this.onMoreTap,
    this.footer,
  });

  /// 카드 스타일
  factory TossPost.card({
    Key? key,
    TossPostAuthor? author,
    required String content,
    List<ImageProvider>? images,
    DateTime? createdAt,
    VoidCallback? onTap,
  }) {
    return _TossPostCard(
      key: key,
      author: author,
      content: content,
      images: images,
      createdAt: createdAt,
      onTap: onTap,
    );
  }

  /// 컴팩트 스타일
  factory TossPost.compact({
    Key? key,
    required String title,
    String? subtitle,
    ImageProvider? thumbnail,
    DateTime? createdAt,
    VoidCallback? onTap,
  }) {
    return _TossPostCompact(
      key: key,
      title: title,
      subtitle: subtitle,
      thumbnail: thumbnail,
      createdAt: createdAt,
      onTap: onTap,
    );
  }

  /// 뉴스 스타일
  factory TossPost.news({
    Key? key,
    required String title,
    required String source,
    ImageProvider? thumbnail,
    DateTime? createdAt,
    VoidCallback? onTap,
  }) {
    return _TossPostNews(
      key: key,
      title: title,
      source: source,
      thumbnail: thumbnail,
      createdAt: createdAt,
      onTap: onTap,
    );
  }

  /// 작성자
  final TossPostAuthor? author;

  /// 내용
  final String content;

  /// 이미지들
  final List<ImageProvider>? images;

  /// 작성 시간
  final DateTime? createdAt;

  /// 좋아요 수
  final int? likes;

  /// 댓글 수
  final int? comments;

  /// 공유 수
  final int? shares;

  /// 좋아요 여부
  final bool isLiked;

  /// 좋아요 콜백
  final VoidCallback? onLike;

  /// 댓글 콜백
  final VoidCallback? onComment;

  /// 공유 콜백
  final VoidCallback? onShare;

  /// 작성자 탭 콜백
  final VoidCallback? onAuthorTap;

  /// 포스트 탭 콜백
  final VoidCallback? onTap;

  /// 더보기 콜백
  final VoidCallback? onMoreTap;

  /// 하단 위젯
  final Widget? footer;

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.inMinutes < 1) return '방금 전';
    if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
    if (diff.inHours < 24) return '${diff.inHours}시간 전';
    if (diff.inDays < 7) return '${diff.inDays}일 전';
    if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}주 전';
    if (diff.inDays < 365) return '${(diff.inDays / 30).floor()}개월 전';
    return '${(diff.inDays / 365).floor()}년 전';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(TossSpacing.md),
        decoration: BoxDecoration(
          color: colors.background,
          border: Border(
            bottom: BorderSide(color: colors.grey100),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 헤더 (작성자 정보)
            if (author != null) ...[
              Row(
                children: [
                  GestureDetector(
                    onTap: onAuthorTap,
                    child: Row(
                      children: [
                        // 아바타
                        CircleAvatar(
                          radius: 20,
                          backgroundImage: author!.avatar,
                          backgroundColor: colors.grey100,
                          child: author!.avatar == null
                              ? Icon(Icons.person, color: colors.grey400)
                              : null,
                        ),
                        const SizedBox(width: TossSpacing.sm),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  author!.name,
                                  style: TossTextStyle.body(
                                    color: colors.grey900,
                                    weight: TossFontWeight.bold,
                                  ),
                                ),
                                if (author!.isVerified) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.verified,
                                    size: 16,
                                    color: colors.primary,
                                  ),
                                ],
                              ],
                            ),
                            if (createdAt != null)
                              Text(
                                _formatTime(createdAt!),
                                style: TossTextStyle.caption(color: colors.grey400),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (onMoreTap != null)
                    IconButton(
                      icon: Icon(Icons.more_horiz, color: colors.grey400),
                      onPressed: onMoreTap,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                ],
              ),
              const SizedBox(height: TossSpacing.md),
            ],

            // 내용
            Text(
              content,
              style: TossTextStyle.body(color: colors.grey900),
            ),

            // 이미지
            if (images != null && images!.isNotEmpty) ...[
              const SizedBox(height: TossSpacing.md),
              _buildImageGrid(context),
            ],

            // 액션 바
            if (onLike != null || onComment != null || onShare != null) ...[
              const SizedBox(height: TossSpacing.md),
              Row(
                children: [
                  if (onLike != null)
                    _ActionButton(
                      icon: isLiked ? Icons.favorite : Icons.favorite_border,
                      label: likes?.toString(),
                      color: isLiked ? colors.red500 : colors.grey500,
                      onTap: onLike!,
                    ),
                  if (onComment != null) ...[
                    const SizedBox(width: TossSpacing.lg),
                    _ActionButton(
                      icon: Icons.chat_bubble_outline,
                      label: comments?.toString(),
                      color: colors.grey500,
                      onTap: onComment!,
                    ),
                  ],
                  if (onShare != null) ...[
                    const SizedBox(width: TossSpacing.lg),
                    _ActionButton(
                      icon: Icons.share_outlined,
                      label: shares?.toString(),
                      color: colors.grey500,
                      onTap: onShare!,
                    ),
                  ],
                ],
              ),
            ],

            // 하단 위젯
            if (footer != null) ...[
              const SizedBox(height: TossSpacing.md),
              footer!,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildImageGrid(BuildContext context) {
    if (images == null || images!.isEmpty) return const SizedBox.shrink();

    if (images!.length == 1) {
      return ClipRRect(
        borderRadius: TossRadius.borderMd,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Image(
            image: images!.first,
            fit: BoxFit.cover,
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: TossRadius.borderMd,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Row(
          children: [
            Expanded(
              child: Image(
                image: images!.first,
                fit: BoxFit.cover,
                height: double.infinity,
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: Image(
                      image: images![1],
                      fit: BoxFit.cover,
                      width: double.infinity,
                    ),
                  ),
                  if (images!.length > 2) ...[
                    const SizedBox(height: 2),
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image(
                            image: images![2],
                            fit: BoxFit.cover,
                          ),
                          if (images!.length > 3)
                            Container(
                              color: Colors.black.withValues(alpha: 0.5),
                              child: Center(
                                child: Text(
                                  '+${images!.length - 3}',
                                  style: TossTextStyle.t4(
                                    color: Colors.white,
                                    weight: TossFontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 포스트 작성자
class TossPostAuthor {
  const TossPostAuthor({
    required this.name,
    this.avatar,
    this.isVerified = false,
    this.subtitle,
  });

  /// 이름
  final String name;

  /// 아바타
  final ImageProvider? avatar;

  /// 인증 여부
  final bool isVerified;

  /// 부제목
  final String? subtitle;
}

/// 액션 버튼
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String? label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: color),
          if (label != null) ...[
            const SizedBox(width: 4),
            Text(
              label!,
              style: TossTextStyle.caption(color: color),
            ),
          ],
        ],
      ),
    );
  }
}

/// 카드 스타일 포스트
class _TossPostCard extends TossPost {
  const _TossPostCard({
    super.key,
    super.author,
    required super.content,
    super.images,
    super.createdAt,
    super.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.all(TossSpacing.md),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: TossRadius.borderLg,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 이미지
            if (images != null && images!.isNotEmpty)
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image(
                    image: images!.first,
                    fit: BoxFit.cover,
                  ),
                ),
              ),

            Padding(
              padding: const EdgeInsets.all(TossSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 내용
                  Text(
                    content,
                    style: TossTextStyle.body(
                      color: colors.grey900,
                      weight: TossFontWeight.medium,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),

                  // 작성자 및 시간
                  if (author != null || createdAt != null) ...[
                    const SizedBox(height: TossSpacing.md),
                    Row(
                      children: [
                        if (author != null) ...[
                          if (author!.avatar != null)
                            CircleAvatar(
                              radius: 12,
                              backgroundImage: author!.avatar,
                            )
                          else
                            CircleAvatar(
                              radius: 12,
                              backgroundColor: colors.grey100,
                              child: Icon(
                                Icons.person,
                                size: 14,
                                color: colors.grey400,
                              ),
                            ),
                          const SizedBox(width: TossSpacing.xs),
                          Text(
                            author!.name,
                            style: TossTextStyle.caption(
                              color: colors.grey600,
                              weight: TossFontWeight.medium,
                            ),
                          ),
                        ],
                        if (createdAt != null) ...[
                          if (author != null)
                            Text(
                              ' · ',
                              style: TossTextStyle.caption(color: colors.grey400),
                            ),
                          Text(
                            _formatTime(createdAt!),
                            style: TossTextStyle.caption(color: colors.grey400),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 컴팩트 스타일 포스트
class _TossPostCompact extends TossPost {
  const _TossPostCompact({
    super.key,
    required this.title,
    this.subtitle,
    this.thumbnail,
    super.createdAt,
    super.onTap,
  }) : super(content: '');

  final String title;
  final String? subtitle;
  final ImageProvider? thumbnail;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: TossSpacing.md,
          vertical: TossSpacing.sm,
        ),
        child: Row(
          children: [
            // 썸네일
            if (thumbnail != null)
              ClipRRect(
                borderRadius: TossRadius.borderSm,
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: Image(
                    image: thumbnail!,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            if (thumbnail != null) const SizedBox(width: TossSpacing.md),

            // 텍스트
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TossTextStyle.body(
                      color: colors.grey900,
                      weight: TossFontWeight.medium,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null || createdAt != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle ?? _formatTime(createdAt!),
                      style: TossTextStyle.caption(color: colors.grey500),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),

            // 화살표
            Icon(
              Icons.chevron_right,
              color: colors.grey300,
            ),
          ],
        ),
      ),
    );
  }
}

/// 뉴스 스타일 포스트
class _TossPostNews extends TossPost {
  const _TossPostNews({
    super.key,
    required this.title,
    required this.source,
    this.thumbnail,
    super.createdAt,
    super.onTap,
  }) : super(content: '');

  final String title;
  final String source;
  final ImageProvider? thumbnail;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(TossSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 텍스트
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TossTextStyle.body(
                      color: colors.grey900,
                      weight: TossFontWeight.medium,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: TossSpacing.sm),
                  Row(
                    children: [
                      Text(
                        source,
                        style: TossTextStyle.caption(color: colors.grey500),
                      ),
                      if (createdAt != null) ...[
                        Text(
                          ' · ',
                          style: TossTextStyle.caption(color: colors.grey400),
                        ),
                        Text(
                          _formatTime(createdAt!),
                          style: TossTextStyle.caption(color: colors.grey400),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            // 썸네일
            if (thumbnail != null) ...[
              const SizedBox(width: TossSpacing.md),
              ClipRRect(
                borderRadius: TossRadius.borderSm,
                child: SizedBox(
                  width: 80,
                  height: 80,
                  child: Image(
                    image: thumbnail!,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 포스트 목록
class TossPostList extends StatelessWidget {
  const TossPostList({
    super.key,
    required this.posts,
    this.onRefresh,
    this.onLoadMore,
    this.isLoading = false,
    this.emptyWidget,
  });

  /// 포스트 목록
  final List<TossPost> posts;

  /// 새로고침 콜백
  final Future<void> Function()? onRefresh;

  /// 더 불러오기 콜백
  final VoidCallback? onLoadMore;

  /// 로딩 상태
  final bool isLoading;

  /// 빈 상태 위젯
  final Widget? emptyWidget;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    if (posts.isEmpty && !isLoading) {
      return emptyWidget ??
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.article_outlined,
                  size: 48,
                  color: colors.grey300,
                ),
                const SizedBox(height: TossSpacing.md),
                Text(
                  '게시물이 없습니다',
                  style: TossTextStyle.body(color: colors.grey500),
                ),
              ],
            ),
          );
    }

    Widget list = ListView.builder(
      itemCount: posts.length + (isLoading ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == posts.length) {
          return Padding(
            padding: const EdgeInsets.all(TossSpacing.lg),
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(colors.primary),
              ),
            ),
          );
        }

        return posts[index];
      },
    );

    if (onRefresh != null) {
      list = RefreshIndicator(
        onRefresh: onRefresh!,
        color: colors.primary,
        child: list,
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollEndNotification &&
            notification.metrics.extentAfter < 200 &&
            onLoadMore != null &&
            !isLoading) {
          onLoadMore!();
        }
        return false;
      },
      child: list,
    );
  }
}
