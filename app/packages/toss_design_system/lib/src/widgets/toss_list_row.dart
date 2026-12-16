import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';
import 'toss_divider.dart';

/// 토스 스타일 리스트 행
///
/// 다크모드를 지원하며, context.tossColors를 통해 적응형 색상을 사용합니다.
///
/// ```dart
/// TossListRow(
///   title: '계좌 이체',
///   subtitle: '토스뱅크 1234-56-7890',
///   leading: Icon(Icons.account_balance),
///   trailing: Text('50,000원'),
///   onTap: () {},
/// )
///
/// TossListRow(
///   title: '알림 설정',
///   trailing: TossSwitch(
///     value: isEnabled,
///     onChanged: (v) {},
///   ),
/// )
/// ```
class TossListRow extends StatelessWidget {
  const TossListRow({
    super.key,
    required this.title,
    this.titleWidget,
    this.subtitle,
    this.subtitleWidget,
    this.leading,
    this.trailing,
    this.onTap,
    this.padding,
    this.minHeight = 56,
    this.showDivider = false,
    this.enabled = true,
  });

  /// 제목 텍스트
  final String title;

  /// 커스텀 제목 위젯 (title보다 우선)
  final Widget? titleWidget;

  /// 부제목 텍스트
  final String? subtitle;

  /// 커스텀 부제목 위젯 (subtitle보다 우선)
  final Widget? subtitleWidget;

  /// 왼쪽 위젯 (아이콘, 아바타 등)
  final Widget? leading;

  /// 오른쪽 위젯 (화살표, 스위치, 뱃지 등)
  final Widget? trailing;

  /// 탭 핸들러
  final VoidCallback? onTap;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 최소 높이
  final double minHeight;

  /// 하단 구분선 표시
  final bool showDivider;

  /// 활성 상태
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: enabled ? onTap : null,
          behavior: HitTestBehavior.opaque,
          child: Container(
            constraints: BoxConstraints(minHeight: minHeight),
            padding: padding ??
                const EdgeInsets.symmetric(
                  horizontal: TossSpacing.md,
                  vertical: TossSpacing.smMd,
                ),
            child: Row(
              children: [
                // Leading
                if (leading != null) ...[
                  IconTheme(
                    data: IconThemeData(
                      color: enabled ? colors.grey700 : colors.grey400,
                      size: 24,
                    ),
                    child: leading!,
                  ),
                  const SizedBox(width: TossSpacing.smMd),
                ],

                // Content (title + subtitle)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      titleWidget ??
                          Text(
                            title,
                            style: TossTextStyle.body(
                              color: enabled ? colors.grey900 : colors.grey400,
                              weight: TossFontWeight.medium,
                            ),
                          ),
                      if (subtitle != null || subtitleWidget != null) ...[
                        const SizedBox(height: 2),
                        subtitleWidget ??
                            Text(
                              subtitle!,
                              style: TossTextStyle.caption(
                                color: enabled
                                    ? colors.grey500
                                    : colors.grey400,
                              ),
                            ),
                      ],
                    ],
                  ),
                ),

                // Trailing
                if (trailing != null) ...[
                  const SizedBox(width: TossSpacing.sm),
                  DefaultTextStyle(
                    style: TossTextStyle.body(
                      color: colors.grey500,
                    ),
                    child: IconTheme(
                      data: IconThemeData(
                        color: colors.grey400,
                        size: 20,
                      ),
                      child: trailing!,
                    ),
                  ),
                ] else if (onTap != null) ...[
                  const SizedBox(width: TossSpacing.sm),
                  Icon(
                    Icons.chevron_right,
                    color: colors.grey300,
                    size: 20,
                  ),
                ],
              ],
            ),
          ),
        ),
        if (showDivider)
          Padding(
            padding: EdgeInsets.only(
              left: leading != null
                  ? TossSpacing.md + 24 + TossSpacing.smMd
                  : TossSpacing.md,
            ),
            child: const TossDivider(),
          ),
      ],
    );
  }
}

/// 토스 스타일 리스트 그룹
///
/// 여러 [TossListRow]를 묶어서 표시합니다.
///
/// ```dart
/// TossListGroup(
///   title: '계좌',
///   children: [
///     TossListRow(title: '토스뱅크', subtitle: '50,000원'),
///     TossListRow(title: '카카오뱅크', subtitle: '100,000원'),
///   ],
/// )
/// ```
class TossListGroup extends StatelessWidget {
  const TossListGroup({
    super.key,
    this.title,
    required this.children,
    this.showDividers = true,
    this.padding,
  });

  /// 그룹 제목
  final String? title;

  /// 리스트 행 목록
  final List<Widget> children;

  /// 행 사이 구분선 표시
  final bool showDividers;

  /// 그룹 패딩
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(
              left: TossSpacing.md,
              right: TossSpacing.md,
              top: TossSpacing.md,
              bottom: TossSpacing.xs,
            ),
            child: Text(
              title!,
              style: TossTextStyle.caption(
                color: colors.grey500,
                weight: TossFontWeight.medium,
              ),
            ),
          ),
        ...List.generate(children.length, (index) {
          final isLast = index == children.length - 1;
          final child = children[index];

          if (showDividers && !isLast && child is TossListRow) {
            return TossListRow(
              key: child.key,
              title: child.title,
              titleWidget: child.titleWidget,
              subtitle: child.subtitle,
              subtitleWidget: child.subtitleWidget,
              leading: child.leading,
              trailing: child.trailing,
              onTap: child.onTap,
              padding: child.padding,
              minHeight: child.minHeight,
              showDivider: true,
              enabled: child.enabled,
            );
          }

          return child;
        }),
      ],
    );
  }
}
