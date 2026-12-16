import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../colors/toss_adaptive_colors.dart';
import 'toss_spacing.dart';

/// 리스트 헤더 타입
enum TossListHeaderType {
  /// 기본 (제목만)
  normal,

  /// 액션 포함 (더보기 버튼 등)
  action,

  /// 카운트 포함 (아이템 개수)
  count,

  /// 서브타이틀 포함
  subtitle,
}

/// 토스 스타일 리스트 헤더
///
/// 리스트 섹션의 상단에 표시되는 헤더 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// // 기본 헤더
/// TossListHeader(title: '최근 거래')
///
/// // 더보기 버튼 포함
/// TossListHeader.action(
///   title: '추천 상품',
///   actionText: '더보기',
///   onAction: () => navigateToMore(),
/// )
///
/// // 카운트 포함
/// TossListHeader.count(
///   title: '알림',
///   count: 5,
/// )
///
/// // 서브타이틀 포함
/// TossListHeader.subtitle(
///   title: '내 계좌',
///   subtitle: '총 3개',
/// )
/// ```
class TossListHeader extends StatelessWidget {
  const TossListHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.actionText,
    this.onAction,
    this.count,
    this.type = TossListHeaderType.normal,
    this.titleStyle,
    this.padding,
    this.showDivider = false,
  });

  /// 액션 버튼 포함 헤더
  factory TossListHeader.action({
    Key? key,
    required String title,
    required String actionText,
    required VoidCallback onAction,
    Widget? leading,
    TextStyle? titleStyle,
    EdgeInsetsGeometry? padding,
  }) {
    return TossListHeader(
      key: key,
      title: title,
      actionText: actionText,
      onAction: onAction,
      leading: leading,
      type: TossListHeaderType.action,
      titleStyle: titleStyle,
      padding: padding,
    );
  }

  /// 카운트 포함 헤더
  factory TossListHeader.count({
    Key? key,
    required String title,
    required int count,
    Widget? leading,
    Widget? trailing,
    TextStyle? titleStyle,
    EdgeInsetsGeometry? padding,
  }) {
    return TossListHeader(
      key: key,
      title: title,
      count: count,
      leading: leading,
      trailing: trailing,
      type: TossListHeaderType.count,
      titleStyle: titleStyle,
      padding: padding,
    );
  }

  /// 서브타이틀 포함 헤더
  factory TossListHeader.subtitle({
    Key? key,
    required String title,
    required String subtitle,
    Widget? leading,
    Widget? trailing,
    VoidCallback? onAction,
    TextStyle? titleStyle,
    EdgeInsetsGeometry? padding,
  }) {
    return TossListHeader(
      key: key,
      title: title,
      subtitle: subtitle,
      leading: leading,
      trailing: trailing,
      onAction: onAction,
      type: TossListHeaderType.subtitle,
      titleStyle: titleStyle,
      padding: padding,
    );
  }

  /// 제목
  final String title;

  /// 서브타이틀
  final String? subtitle;

  /// 좌측 위젯
  final Widget? leading;

  /// 우측 위젯
  final Widget? trailing;

  /// 액션 텍스트
  final String? actionText;

  /// 액션 콜백
  final VoidCallback? onAction;

  /// 카운트
  final int? count;

  /// 헤더 타입
  final TossListHeaderType type;

  /// 제목 스타일
  final TextStyle? titleStyle;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 하단 구분선 표시
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: padding ??
              const EdgeInsets.symmetric(
                horizontal: TossSpacing.md,
                vertical: TossSpacing.smMd,
              ),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: TossSpacing.sm),
              ],
              Expanded(
                child: _buildTitleSection(colors),
              ),
              _buildTrailingSection(colors),
            ],
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            thickness: 1,
            color: colors.grey100,
          ),
      ],
    );
  }

  Widget _buildTitleSection(TossAdaptiveColors colors) {
    switch (type) {
      case TossListHeaderType.subtitle:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: titleStyle ??
                  TossTextStyle.t6(
                    color: colors.grey900,
                    weight: TossFontWeight.semiBold,
                  ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: TossTextStyle.caption(color: colors.grey500),
              ),
            ],
          ],
        );

      case TossListHeaderType.count:
        return Row(
          children: [
            Text(
              title,
              style: titleStyle ??
                  TossTextStyle.t6(
                    color: colors.grey900,
                    weight: TossFontWeight.semiBold,
                  ),
            ),
            if (count != null) ...[
              const SizedBox(width: TossSpacing.xs),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  count.toString(),
                  style: TossTextStyle.hint(
                    color: Colors.white,
                    weight: TossFontWeight.semiBold,
                  ),
                ),
              ),
            ],
          ],
        );

      default:
        return Text(
          title,
          style: titleStyle ??
              TossTextStyle.t6(
                color: colors.grey900,
                weight: TossFontWeight.semiBold,
              ),
        );
    }
  }

  Widget _buildTrailingSection(TossAdaptiveColors colors) {
    if (trailing != null) {
      return trailing!;
    }

    if (type == TossListHeaderType.action && actionText != null) {
      return GestureDetector(
        onTap: onAction,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              actionText!,
              style: TossTextStyle.caption(color: colors.grey500),
            ),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: colors.grey400,
            ),
          ],
        ),
      );
    }

    if (onAction != null) {
      return GestureDetector(
        onTap: onAction,
        child: Icon(
          Icons.chevron_right,
          size: 20,
          color: colors.grey400,
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

/// 섹션 헤더 (큰 제목용)
///
/// 화면의 주요 섹션을 구분하는 큰 헤더입니다.
class TossSectionHeader extends StatelessWidget {
  const TossSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.padding,
    this.backgroundColor,
  });

  /// 제목
  final String title;

  /// 서브타이틀
  final String? subtitle;

  /// 우측 위젯
  final Widget? trailing;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 배경색
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      width: double.infinity,
      color: backgroundColor,
      padding: padding ??
          const EdgeInsets.only(
            left: TossSpacing.md,
            right: TossSpacing.md,
            top: TossSpacing.lg,
            bottom: TossSpacing.sm,
          ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TossTextStyle.t4(
                    color: colors.grey900,
                    weight: TossFontWeight.bold,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: TossSpacing.xxs),
                  Text(
                    subtitle!,
                    style: TossTextStyle.body(color: colors.grey500),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
