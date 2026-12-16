import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../colors/toss_adaptive_colors.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';
import 'toss_badge.dart';

/// 메뉴 아이템 타입
enum TossMenuItemType {
  /// 기본
  normal,

  /// 파괴적 (삭제 등)
  destructive,

  /// 비활성화
  disabled,
}

/// 토스 스타일 메뉴 아이템
///
/// 메뉴, 드롭다운, 액션 시트에서 사용되는 아이템 컴포넌트입니다.
class TossMenuItem extends StatelessWidget {
  const TossMenuItem({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.icon,
    this.badge,
    this.type = TossMenuItemType.normal,
    this.showArrow = false,
    this.selected = false,
    this.onTap,
    this.padding,
  });

  /// 파괴적 메뉴 아이템 (삭제 등)
  factory TossMenuItem.destructive({
    Key? key,
    required String title,
    String? subtitle,
    IconData? icon,
    VoidCallback? onTap,
    EdgeInsetsGeometry? padding,
  }) {
    return TossMenuItem(
      key: key,
      title: title,
      subtitle: subtitle,
      icon: icon,
      type: TossMenuItemType.destructive,
      onTap: onTap,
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

  /// 아이콘
  final IconData? icon;

  /// 배지
  final String? badge;

  /// 아이템 타입
  final TossMenuItemType type;

  /// 화살표 표시
  final bool showArrow;

  /// 선택 상태
  final bool selected;

  /// 탭 콜백
  final VoidCallback? onTap;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  Color _getTitleColor(TossAdaptiveColors colors) {
    switch (type) {
      case TossMenuItemType.destructive:
        return colors.red500;
      case TossMenuItemType.disabled:
        return colors.grey400;
      default:
        return colors.grey900;
    }
  }

  Color _getIconColor(TossAdaptiveColors colors) {
    switch (type) {
      case TossMenuItemType.destructive:
        return colors.red500;
      case TossMenuItemType.disabled:
        return colors.grey300;
      default:
        return colors.grey700;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final isDisabled = type == TossMenuItemType.disabled;

    return Material(
      color: selected ? colors.blue50 : Colors.transparent,
      child: InkWell(
        onTap: isDisabled ? null : onTap,
        child: Padding(
          padding: padding ??
              const EdgeInsets.symmetric(
                horizontal: TossSpacing.md,
                vertical: TossSpacing.smMd,
              ),
          child: Row(
            children: [
              // 리딩 위젯 또는 아이콘
              if (leading != null) ...[
                leading!,
                const SizedBox(width: TossSpacing.smMd),
              ] else if (icon != null) ...[
                Icon(
                  icon,
                  size: 22,
                  color: _getIconColor(colors),
                ),
                const SizedBox(width: TossSpacing.smMd),
              ],

              // 타이틀 & 서브타이틀
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: TossTextStyle.body(
                              color: _getTitleColor(colors),
                              weight: TossFontWeight.regular,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: TossSpacing.xs),
                          TossBadge(
                            text: badge!,
                            type: TossBadgeType.danger,
                            size: TossBadgeSize.small,
                          ),
                        ],
                      ],
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TossTextStyle.caption(color: colors.grey500),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),

              // 트레일링
              if (trailing != null) ...[
                const SizedBox(width: TossSpacing.sm),
                trailing!,
              ],

              // 선택 표시
              if (selected && trailing == null) ...[
                const SizedBox(width: TossSpacing.sm),
                Icon(
                  Icons.check,
                  size: 20,
                  color: colors.primary,
                ),
              ],

              // 화살표
              if (showArrow && !selected) ...[
                const SizedBox(width: TossSpacing.sm),
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: colors.grey400,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 토스 스타일 메뉴
///
/// 메뉴 아이템 목록을 표시하는 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossMenu(
///   items: [
///     TossMenuItem(title: '프로필 수정', icon: Icons.edit),
///     TossMenuItem(title: '알림 설정', icon: Icons.notifications),
///     TossMenuItem.destructive(title: '로그아웃', icon: Icons.logout),
///   ],
/// )
/// ```
class TossMenu extends StatelessWidget {
  const TossMenu({
    super.key,
    required this.items,
    this.header,
    this.footer,
    this.showDivider = true,
    this.backgroundColor,
    this.borderRadius,
    this.padding,
  });

  /// 메뉴 아이템 목록
  final List<TossMenuItem> items;

  /// 헤더 위젯
  final Widget? header;

  /// 푸터 위젯
  final Widget? footer;

  /// 구분선 표시
  final bool showDivider;

  /// 배경색
  final Color? backgroundColor;

  /// 모서리 둥글기
  final BorderRadius? borderRadius;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? colors.floatBackground,
        borderRadius: borderRadius ?? TossRadius.borderMd,
      ),
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null) header!,
          ...List.generate(items.length * 2 - 1, (index) {
            if (index.isOdd && showDivider) {
              return Divider(
                height: 1,
                thickness: 1,
                color: colors.grey100,
                indent: TossSpacing.md,
                endIndent: TossSpacing.md,
              );
            }
            return items[index ~/ 2];
          }),
          if (footer != null) footer!,
        ],
      ),
    );
  }
}

/// 토스 스타일 팝업 메뉴
///
/// 팝업으로 표시되는 메뉴 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossPopupMenu(
///   items: [
///     TossPopupMenuItem(title: '복사', icon: Icons.copy),
///     TossPopupMenuItem(title: '공유', icon: Icons.share),
///     TossPopupMenuItem.destructive(title: '삭제', icon: Icons.delete),
///   ],
///   child: Icon(Icons.more_vert),
/// )
/// ```
class TossPopupMenu extends StatelessWidget {
  const TossPopupMenu({
    super.key,
    required this.items,
    required this.child,
    this.offset = Offset.zero,
    this.onOpened,
    this.onClosed,
  });

  /// 메뉴 아이템 목록
  final List<TossPopupMenuItem> items;

  /// 트리거 위젯
  final Widget child;

  /// 오프셋
  final Offset offset;

  /// 열림 콜백
  final VoidCallback? onOpened;

  /// 닫힘 콜백
  final VoidCallback? onClosed;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return PopupMenuButton<int>(
      offset: offset,
      shape: RoundedRectangleBorder(
        borderRadius: TossRadius.borderMd,
      ),
      color: colors.floatBackground,
      elevation: 8,
      onOpened: onOpened,
      onCanceled: onClosed,
      onSelected: (index) {
        items[index].onTap?.call();
        onClosed?.call();
      },
      itemBuilder: (context) {
        return List.generate(items.length, (index) {
          final item = items[index];
          return PopupMenuItem<int>(
            value: index,
            enabled: item.type != TossMenuItemType.disabled,
            padding: EdgeInsets.zero,
            child: _buildPopupItem(colors, item),
          );
        });
      },
      child: child,
    );
  }

  Widget _buildPopupItem(TossAdaptiveColors colors, TossPopupMenuItem item) {
    Color textColor;
    Color iconColor;

    switch (item.type) {
      case TossMenuItemType.destructive:
        textColor = colors.red500;
        iconColor = colors.red500;
        break;
      case TossMenuItemType.disabled:
        textColor = colors.grey400;
        iconColor = colors.grey300;
        break;
      default:
        textColor = colors.grey900;
        iconColor = colors.grey700;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TossSpacing.md,
        vertical: TossSpacing.sm,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (item.icon != null) ...[
            Icon(
              item.icon,
              size: 20,
              color: iconColor,
            ),
            const SizedBox(width: TossSpacing.smMd),
          ],
          Text(
            item.title,
            style: TossTextStyle.body(color: textColor),
          ),
        ],
      ),
    );
  }
}

/// 팝업 메뉴 아이템
class TossPopupMenuItem {
  const TossPopupMenuItem({
    required this.title,
    this.icon,
    this.type = TossMenuItemType.normal,
    this.onTap,
  });

  /// 파괴적 아이템
  factory TossPopupMenuItem.destructive({
    required String title,
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return TossPopupMenuItem(
      title: title,
      icon: icon,
      type: TossMenuItemType.destructive,
      onTap: onTap,
    );
  }

  /// 제목
  final String title;

  /// 아이콘
  final IconData? icon;

  /// 타입
  final TossMenuItemType type;

  /// 탭 콜백
  final VoidCallback? onTap;
}

/// 토스 스타일 컨텍스트 메뉴
///
/// 길게 누르면 표시되는 컨텍스트 메뉴입니다.
class TossContextMenu extends StatelessWidget {
  const TossContextMenu({
    super.key,
    required this.items,
    required this.child,
  });

  /// 메뉴 아이템 목록
  final List<TossPopupMenuItem> items;

  /// 자식 위젯
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: () => _showContextMenu(context),
      child: child,
    );
  }

  void _showContextMenu(BuildContext context) {
    final colors = context.tossColors;
    final RenderBox renderBox = context.findRenderObject() as RenderBox;
    final position = renderBox.localToGlobal(Offset.zero);

    showMenu<int>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy + renderBox.size.height,
        position.dx + renderBox.size.width,
        position.dy + renderBox.size.height + 200,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: TossRadius.borderMd,
      ),
      color: colors.floatBackground,
      elevation: 8,
      items: List.generate(items.length, (index) {
        final item = items[index];
        Color textColor;
        Color iconColor;

        switch (item.type) {
          case TossMenuItemType.destructive:
            textColor = colors.red500;
            iconColor = colors.red500;
            break;
          case TossMenuItemType.disabled:
            textColor = colors.grey400;
            iconColor = colors.grey300;
            break;
          default:
            textColor = colors.grey900;
            iconColor = colors.grey700;
        }

        return PopupMenuItem<int>(
          value: index,
          enabled: item.type != TossMenuItemType.disabled,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.icon != null) ...[
                Icon(item.icon, size: 20, color: iconColor),
                const SizedBox(width: TossSpacing.smMd),
              ],
              Text(item.title, style: TossTextStyle.body(color: textColor)),
            ],
          ),
        );
      }),
    ).then((value) {
      if (value != null) {
        items[value].onTap?.call();
      }
    });
  }
}
