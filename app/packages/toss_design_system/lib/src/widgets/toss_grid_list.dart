import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../colors/toss_adaptive_colors.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 그리드 아이템 타입
enum TossGridItemType {
  /// 기본
  normal,

  /// 아이콘 중심
  icon,

  /// 이미지 중심
  image,

  /// 카드 스타일
  card,
}

/// 토스 스타일 그리드 아이템
///
/// 그리드 레이아웃에서 사용되는 개별 아이템 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossGridItem(
///   icon: Icons.send,
///   label: '송금',
///   onTap: () => navigateToSend(),
/// )
///
/// TossGridItem.image(
///   imageUrl: 'https://example.com/image.jpg',
///   label: '상품명',
///   sublabel: '10,000원',
///   onTap: () => navigateToProduct(),
/// )
/// ```
class TossGridItem extends StatelessWidget {
  const TossGridItem({
    super.key,
    required this.label,
    this.sublabel,
    this.icon,
    this.iconWidget,
    this.iconColor,
    this.iconBackgroundColor,
    this.image,
    this.type = TossGridItemType.normal,
    this.badge,
    this.isNew = false,
    this.isDisabled = false,
    this.onTap,
    this.onLongPress,
  });

  /// 아이콘 중심 스타일
  factory TossGridItem.icon({
    Key? key,
    required IconData icon,
    required String label,
    String? sublabel,
    Color? iconColor,
    Color? iconBackgroundColor,
    String? badge,
    bool isNew = false,
    bool isDisabled = false,
    VoidCallback? onTap,
  }) {
    return TossGridItem(
      key: key,
      icon: icon,
      label: label,
      sublabel: sublabel,
      iconColor: iconColor,
      iconBackgroundColor: iconBackgroundColor,
      type: TossGridItemType.icon,
      badge: badge,
      isNew: isNew,
      isDisabled: isDisabled,
      onTap: onTap,
    );
  }

  /// 이미지 스타일
  factory TossGridItem.image({
    Key? key,
    required Widget image,
    required String label,
    String? sublabel,
    String? badge,
    bool isNew = false,
    bool isDisabled = false,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
  }) {
    return TossGridItem(
      key: key,
      image: image,
      label: label,
      sublabel: sublabel,
      type: TossGridItemType.image,
      badge: badge,
      isNew: isNew,
      isDisabled: isDisabled,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }

  /// 카드 스타일
  factory TossGridItem.card({
    Key? key,
    required Widget image,
    required String label,
    String? sublabel,
    String? badge,
    bool isNew = false,
    bool isDisabled = false,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
  }) {
    return TossGridItem(
      key: key,
      image: image,
      label: label,
      sublabel: sublabel,
      type: TossGridItemType.card,
      badge: badge,
      isNew: isNew,
      isDisabled: isDisabled,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }

  /// 레이블
  final String label;

  /// 서브레이블
  final String? sublabel;

  /// 아이콘
  final IconData? icon;

  /// 커스텀 아이콘 위젯
  final Widget? iconWidget;

  /// 아이콘 색상
  final Color? iconColor;

  /// 아이콘 배경 색상
  final Color? iconBackgroundColor;

  /// 이미지 위젯
  final Widget? image;

  /// 아이템 타입
  final TossGridItemType type;

  /// 배지 텍스트
  final String? badge;

  /// 새로운 아이템 여부
  final bool isNew;

  /// 비활성화 여부
  final bool isDisabled;

  /// 탭 콜백
  final VoidCallback? onTap;

  /// 롱프레스 콜백
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final opacity = isDisabled ? 0.4 : 1.0;

    Widget content;

    switch (type) {
      case TossGridItemType.icon:
        content = _buildIconItem(colors, opacity);
        break;
      case TossGridItemType.image:
        content = _buildImageItem(colors, opacity);
        break;
      case TossGridItemType.card:
        content = _buildCardItem(colors, opacity);
        break;
      default:
        content = _buildNormalItem(colors, opacity);
    }

    return GestureDetector(
      onTap: isDisabled ? null : onTap,
      onLongPress: isDisabled ? null : onLongPress,
      child: content,
    );
  }

  Widget _buildNormalItem(TossAdaptiveColors colors, double opacity) {
    return Opacity(
      opacity: opacity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null || iconWidget != null)
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: iconBackgroundColor ?? colors.grey100,
                borderRadius: TossRadius.borderMd,
              ),
              child: iconWidget ??
                  Icon(
                    icon,
                    size: 24,
                    color: iconColor ?? colors.grey700,
                  ),
            ),
          const SizedBox(height: TossSpacing.xs),
          Text(
            label,
            style: TossTextStyle.caption(color: colors.grey900),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (sublabel != null) ...[
            const SizedBox(height: 2),
            Text(
              sublabel!,
              style: TossTextStyle.hint(color: colors.grey500),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildIconItem(TossAdaptiveColors colors, double opacity) {
    return Opacity(
      opacity: opacity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: iconBackgroundColor ?? colors.grey100,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: iconWidget ??
                    Icon(
                      icon,
                      size: 28,
                      color: iconColor ?? colors.primary,
                    ),
              ),
              if (badge != null || isNew)
                Positioned(
                  top: -4,
                  right: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.red500,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      badge ?? 'N',
                      style: TossTextStyle.hint(
                        color: Colors.white,
                        weight: TossFontWeight.semiBold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: TossSpacing.xs),
          Text(
            label,
            style: TossTextStyle.caption(color: colors.grey900),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (sublabel != null) ...[
            const SizedBox(height: 2),
            Text(
              sublabel!,
              style: TossTextStyle.hint(color: colors.grey500),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildImageItem(TossAdaptiveColors colors, double opacity) {
    return Opacity(
      opacity: opacity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: TossRadius.borderMd,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: image,
                ),
              ),
              if (badge != null || isNew)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isNew ? colors.red500 : colors.primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      badge ?? 'NEW',
                      style: TossTextStyle.hint(
                        color: Colors.white,
                        weight: TossFontWeight.semiBold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: TossSpacing.xs),
          Text(
            label,
            style: TossTextStyle.caption(color: colors.grey900),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (sublabel != null) ...[
            const SizedBox(height: 2),
            Text(
              sublabel!,
              style: TossTextStyle.body(
                color: colors.grey900,
                weight: TossFontWeight.semiBold,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCardItem(TossAdaptiveColors colors, double opacity) {
    return Opacity(
      opacity: opacity,
      child: Container(
        decoration: BoxDecoration(
          color: colors.floatBackground,
          borderRadius: TossRadius.borderMd,
          boxShadow: [
            BoxShadow(
              color: colors.grey900.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (image != null)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: image,
              ),
            Padding(
              padding: const EdgeInsets.all(TossSpacing.smMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (badge != null) ...[
                    Text(
                      badge!,
                      style: TossTextStyle.hint(
                        color: colors.primary,
                        weight: TossFontWeight.semiBold,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    label,
                    style: TossTextStyle.body(
                      color: colors.grey900,
                      weight: TossFontWeight.medium,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (sublabel != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      sublabel!,
                      style: TossTextStyle.caption(color: colors.grey500),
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

/// 토스 스타일 그리드 리스트
///
/// 그리드 레이아웃으로 아이템을 배치하는 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossGridList(
///   crossAxisCount: 4,
///   children: [
///     TossGridItem.icon(icon: Icons.send, label: '송금'),
///     TossGridItem.icon(icon: Icons.receipt, label: '결제'),
///     TossGridItem.icon(icon: Icons.credit_card, label: '카드'),
///     TossGridItem.icon(icon: Icons.savings, label: '저축'),
///   ],
/// )
/// ```
class TossGridList extends StatelessWidget {
  const TossGridList({
    super.key,
    required this.children,
    this.crossAxisCount = 4,
    this.mainAxisSpacing = TossSpacing.md,
    this.crossAxisSpacing = TossSpacing.md,
    this.childAspectRatio = 1.0,
    this.padding,
    this.shrinkWrap = true,
    this.physics,
    this.header,
    this.footer,
  });

  /// 3열 그리드
  factory TossGridList.threeColumn({
    Key? key,
    required List<Widget> children,
    double mainAxisSpacing = TossSpacing.md,
    double crossAxisSpacing = TossSpacing.md,
    EdgeInsetsGeometry? padding,
    Widget? header,
    Widget? footer,
  }) {
    return TossGridList(
      key: key,
      crossAxisCount: 3,
      mainAxisSpacing: mainAxisSpacing,
      crossAxisSpacing: crossAxisSpacing,
      childAspectRatio: 0.85,
      padding: padding,
      header: header,
      footer: footer,
      children: children,
    );
  }

  /// 2열 그리드 (카드 스타일)
  factory TossGridList.twoColumn({
    Key? key,
    required List<Widget> children,
    double mainAxisSpacing = TossSpacing.md,
    double crossAxisSpacing = TossSpacing.md,
    EdgeInsetsGeometry? padding,
    Widget? header,
    Widget? footer,
  }) {
    return TossGridList(
      key: key,
      crossAxisCount: 2,
      mainAxisSpacing: mainAxisSpacing,
      crossAxisSpacing: crossAxisSpacing,
      childAspectRatio: 0.75,
      padding: padding,
      header: header,
      footer: footer,
      children: children,
    );
  }

  /// 아이템 목록
  final List<Widget> children;

  /// 열 수
  final int crossAxisCount;

  /// 세로 간격
  final double mainAxisSpacing;

  /// 가로 간격
  final double crossAxisSpacing;

  /// 자식 종횡비
  final double childAspectRatio;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// shrinkWrap
  final bool shrinkWrap;

  /// 스크롤 물리
  final ScrollPhysics? physics;

  /// 헤더
  final Widget? header;

  /// 푸터
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (header != null) header!,
        GridView.count(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: mainAxisSpacing,
          crossAxisSpacing: crossAxisSpacing,
          childAspectRatio: childAspectRatio,
          padding: padding ?? const EdgeInsets.all(TossSpacing.md),
          shrinkWrap: shrinkWrap,
          physics: physics ?? const NeverScrollableScrollPhysics(),
          children: children,
        ),
        if (footer != null) footer!,
      ],
    );
  }
}

/// 수평 스크롤 그리드
///
/// 가로로 스크롤되는 그리드 리스트입니다.
class TossHorizontalGridList extends StatelessWidget {
  const TossHorizontalGridList({
    super.key,
    required this.children,
    this.itemWidth = 100,
    this.itemHeight,
    this.spacing = TossSpacing.sm,
    this.padding,
    this.header,
  });

  /// 아이템 목록
  final List<Widget> children;

  /// 아이템 너비
  final double itemWidth;

  /// 아이템 높이
  final double? itemHeight;

  /// 아이템 간격
  final double spacing;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 헤더
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (header != null) header!,
        SizedBox(
          height: itemHeight ?? 120,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: padding ??
                const EdgeInsets.symmetric(horizontal: TossSpacing.md),
            itemCount: children.length,
            separatorBuilder: (context, index) => SizedBox(width: spacing),
            itemBuilder: (context, index) => SizedBox(
              width: itemWidth,
              child: children[index],
            ),
          ),
        ),
      ],
    );
  }
}
