import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../colors/toss_adaptive_colors.dart';
import 'toss_spacing.dart';
import 'toss_badge.dart';

/// 게시판 행 타입
enum TossBoardRowType {
  /// 기본 게시글
  normal,

  /// 공지사항
  notice,

  /// 인기 게시글
  popular,

  /// 새 게시글
  newPost,
}

/// 토스 스타일 게시판 행
///
/// 게시판, 공지사항, 뉴스 피드 등에서 사용되는 행 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// // 기본 게시글
/// TossBoardRow(
///   title: '토스 앱 업데이트 안내',
///   onTap: () => navigateToPost(),
/// )
///
/// // 공지사항
/// TossBoardRow.notice(
///   title: '[필독] 서비스 점검 안내',
///   date: '2024.01.15',
///   onTap: () => navigateToNotice(),
/// )
///
/// // 상세 정보 포함
/// TossBoardRow(
///   title: '이번 달 인기 게시글',
///   subtitle: '조회수 1,234회',
///   date: '2024.01.15',
///   commentCount: 42,
///   isNew: true,
///   onTap: () => navigateToPost(),
/// )
/// ```
class TossBoardRow extends StatelessWidget {
  const TossBoardRow({
    super.key,
    required this.title,
    this.subtitle,
    this.date,
    this.author,
    this.viewCount,
    this.commentCount,
    this.likeCount,
    this.type = TossBoardRowType.normal,
    this.isNew = false,
    this.isPinned = false,
    this.thumbnail,
    this.badge,
    this.trailing,
    this.onTap,
    this.padding,
  });

  /// 공지사항 스타일
  factory TossBoardRow.notice({
    Key? key,
    required String title,
    String? subtitle,
    String? date,
    bool isPinned = true,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return TossBoardRow(
      key: key,
      title: title,
      subtitle: subtitle,
      date: date,
      type: TossBoardRowType.notice,
      isPinned: isPinned,
      badge: '공지',
      trailing: trailing,
      onTap: onTap,
    );
  }

  /// 인기 게시글 스타일
  factory TossBoardRow.popular({
    Key? key,
    required String title,
    String? subtitle,
    String? date,
    String? author,
    int? viewCount,
    int? commentCount,
    int? likeCount,
    Widget? thumbnail,
    VoidCallback? onTap,
  }) {
    return TossBoardRow(
      key: key,
      title: title,
      subtitle: subtitle,
      date: date,
      author: author,
      viewCount: viewCount,
      commentCount: commentCount,
      likeCount: likeCount,
      type: TossBoardRowType.popular,
      badge: '인기',
      thumbnail: thumbnail,
      onTap: onTap,
    );
  }

  /// 제목
  final String title;

  /// 부제목/미리보기
  final String? subtitle;

  /// 날짜
  final String? date;

  /// 작성자
  final String? author;

  /// 조회수
  final int? viewCount;

  /// 댓글 수
  final int? commentCount;

  /// 좋아요 수
  final int? likeCount;

  /// 행 타입
  final TossBoardRowType type;

  /// 새 게시글 여부
  final bool isNew;

  /// 상단 고정 여부
  final bool isPinned;

  /// 썸네일 이미지
  final Widget? thumbnail;

  /// 배지 텍스트
  final String? badge;

  /// 우측 위젯
  final Widget? trailing;

  /// 탭 콜백
  final VoidCallback? onTap;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  TossBadgeType _getBadgeType(TossBoardRowType type) {
    switch (type) {
      case TossBoardRowType.notice:
        return TossBadgeType.primary;
      case TossBoardRowType.popular:
        return TossBadgeType.danger;
      case TossBoardRowType.newPost:
        return TossBadgeType.success;
      case TossBoardRowType.normal:
        return TossBadgeType.info;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Material(
      color: isPinned ? colors.grey50 : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding ??
              const EdgeInsets.symmetric(
                horizontal: TossSpacing.md,
                vertical: TossSpacing.smMd,
              ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 썸네일
              if (thumbnail != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: thumbnail,
                  ),
                ),
                const SizedBox(width: TossSpacing.smMd),
              ],

              // 콘텐츠
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 배지 + 제목
                    Row(
                      children: [
                        if (badge != null) ...[
                          TossBadge(
                            text: badge!,
                            size: TossBadgeSize.small,
                            type: _getBadgeType(type),
                          ),
                          const SizedBox(width: TossSpacing.xs),
                        ],
                        if (isNew) ...[
                          const TossBadge(
                            text: 'N',
                            size: TossBadgeSize.small,
                            type: TossBadgeType.danger,
                          ),
                          const SizedBox(width: TossSpacing.xs),
                        ],
                        Expanded(
                          child: Text(
                            title,
                            style: TossTextStyle.body(
                              color: colors.grey900,
                              weight: isPinned
                                  ? TossFontWeight.semiBold
                                  : TossFontWeight.regular,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),

                    // 부제목
                    if (subtitle != null) ...[
                      const SizedBox(height: TossSpacing.xxs),
                      Text(
                        subtitle!,
                        style: TossTextStyle.caption(color: colors.grey500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    // 메타 정보
                    const SizedBox(height: TossSpacing.xs),
                    _buildMetaInfo(colors),
                  ],
                ),
              ),

              // 우측 위젯
              if (trailing != null) ...[
                const SizedBox(width: TossSpacing.sm),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetaInfo(TossAdaptiveColors colors) {
    final List<String> metaParts = [];

    if (author != null) metaParts.add(author!);
    if (date != null) metaParts.add(date!);
    if (viewCount != null) metaParts.add('조회 $viewCount');
    if (commentCount != null && commentCount! > 0) {
      metaParts.add('댓글 $commentCount');
    }
    if (likeCount != null && likeCount! > 0) {
      metaParts.add('좋아요 $likeCount');
    }

    if (metaParts.isEmpty) return const SizedBox.shrink();

    return Text(
      metaParts.join(' · '),
      style: TossTextStyle.hint(color: colors.grey400),
    );
  }
}

/// 게시판 행 그룹
///
/// 여러 게시판 행을 그룹화하여 표시합니다.
class TossBoardRowGroup extends StatelessWidget {
  const TossBoardRowGroup({
    super.key,
    required this.children,
    this.header,
    this.showDivider = true,
    this.onViewMore,
  });

  /// 행 목록
  final List<TossBoardRow> children;

  /// 헤더 위젯
  final Widget? header;

  /// 구분선 표시 여부
  final bool showDivider;

  /// 더보기 콜백
  final VoidCallback? onViewMore;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (header != null) header!,
        ...List.generate(children.length * 2 - 1, (index) {
          if (index.isOdd && showDivider) {
            return Divider(
              height: 1,
              thickness: 1,
              color: colors.grey100,
              indent: TossSpacing.md,
              endIndent: TossSpacing.md,
            );
          }
          return children[index ~/ 2];
        }),
        if (onViewMore != null)
          InkWell(
            onTap: onViewMore,
            child: Padding(
              padding: const EdgeInsets.all(TossSpacing.md),
              child: Center(
                child: Text(
                  '더보기',
                  style: TossTextStyle.caption(color: colors.grey500),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
