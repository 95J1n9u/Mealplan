import 'package:material_ui/material_ui.dart';
import '../colors/toss_adaptive_colors.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 뱃지 타입
enum TossBadgeType {
  /// 기본 (파란색)
  primary,

  /// 성공 (초록색)
  success,

  /// 경고 (주황색)
  warning,

  /// 위험 (빨간색)
  danger,

  /// 정보 (회색)
  info,

  /// 비활성 (연한 회색)
  disabled,
}

/// 뱃지 크기
enum TossBadgeSize {
  small,
  medium,
  large,
}

/// 토스 스타일 뱃지
///
/// 다크모드를 지원하며, context.tossColors를 통해 적응형 색상을 사용합니다.
///
/// ```dart
/// TossBadge(text: 'NEW')
///
/// TossBadge(
///   text: '완료',
///   type: TossBadgeType.success,
/// )
///
/// TossBadge.dot() // 알림 점
/// ```
class TossBadge extends StatelessWidget {
  const TossBadge({
    super.key,
    required this.text,
    this.type = TossBadgeType.primary,
    this.size = TossBadgeSize.medium,
    this.icon,
    this.outlined = false,
  })  : _isDot = false,
        _dotSize = 0;

  /// 점 형태의 알림 뱃지
  const TossBadge.dot({
    super.key,
    this.type = TossBadgeType.danger,
    double dotSize = 8,
  })  : text = '',
        size = TossBadgeSize.small,
        icon = null,
        outlined = false,
        _isDot = true,
        _dotSize = dotSize;

  /// 숫자 뱃지
  factory TossBadge.count({
    Key? key,
    required int count,
    int maxCount = 99,
    TossBadgeType type = TossBadgeType.danger,
    TossBadgeSize size = TossBadgeSize.small,
  }) {
    final displayText = count > maxCount ? '$maxCount+' : count.toString();
    return TossBadge(
      key: key,
      text: displayText,
      type: type,
      size: size,
    );
  }

  final String text;
  final TossBadgeType type;
  final TossBadgeSize size;
  final IconData? icon;
  final bool outlined;
  final bool _isDot;
  final double _dotSize;

  Color _backgroundColor(TossAdaptiveColors colors) {
    if (outlined) return Colors.transparent;

    switch (type) {
      case TossBadgeType.primary:
        return colors.blue50;
      case TossBadgeType.success:
        return colors.green50;
      case TossBadgeType.warning:
        return colors.orange50;
      case TossBadgeType.danger:
        return colors.red50;
      case TossBadgeType.info:
        return colors.grey100;
      case TossBadgeType.disabled:
        return colors.grey50;
    }
  }

  Color _textColor(TossAdaptiveColors colors) {
    switch (type) {
      case TossBadgeType.primary:
        return colors.primary;
      case TossBadgeType.success:
        return colors.green500;
      case TossBadgeType.warning:
        return colors.orange500;
      case TossBadgeType.danger:
        return colors.red500;
      case TossBadgeType.info:
        return colors.grey600;
      case TossBadgeType.disabled:
        return colors.grey400;
    }
  }

  Color _solidBackgroundColor(TossAdaptiveColors colors) {
    switch (type) {
      case TossBadgeType.primary:
        return colors.primary;
      case TossBadgeType.success:
        return colors.green500;
      case TossBadgeType.warning:
        return colors.orange500;
      case TossBadgeType.danger:
        return colors.red500;
      case TossBadgeType.info:
        return colors.grey500;
      case TossBadgeType.disabled:
        return colors.grey300;
    }
  }

  EdgeInsets get _padding {
    switch (size) {
      case TossBadgeSize.small:
        return const EdgeInsets.symmetric(
          horizontal: TossSpacing.xs,
          vertical: 2,
        );
      case TossBadgeSize.medium:
        return const EdgeInsets.symmetric(
          horizontal: TossSpacing.sm,
          vertical: TossSpacing.xs,
        );
      case TossBadgeSize.large:
        return const EdgeInsets.symmetric(
          horizontal: TossSpacing.smMd,
          vertical: TossSpacing.sm,
        );
    }
  }

  TextStyle _textStyle(TossAdaptiveColors colors) {
    final color = _textColor(colors);
    switch (size) {
      case TossBadgeSize.small:
        return TossTextStyle.hint(
          color: color,
          weight: TossFontWeight.semiBold,
        );
      case TossBadgeSize.medium:
        return TossTextStyle.caption(
          color: color,
          weight: TossFontWeight.semiBold,
        );
      case TossBadgeSize.large:
        return TossTextStyle.label(
          color: color,
          weight: TossFontWeight.semiBold,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    // Dot badge
    if (_isDot) {
      return Container(
        width: _dotSize,
        height: _dotSize,
        decoration: BoxDecoration(
          color: _solidBackgroundColor(colors),
          shape: BoxShape.circle,
        ),
      );
    }

    final textColor = _textColor(colors);

    // Regular badge
    return Container(
      padding: _padding,
      decoration: BoxDecoration(
        color: _backgroundColor(colors),
        borderRadius: TossRadius.borderFull,
        border: outlined
            ? Border.all(color: textColor, width: 1)
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: size == TossBadgeSize.small ? 12 : 14,
              color: textColor,
            ),
            const SizedBox(width: 2),
          ],
          Text(text, style: _textStyle(colors)),
        ],
      ),
    );
  }
}

/// 뱃지가 붙은 위젯을 감싸는 래퍼
class TossBadgeWrapper extends StatelessWidget {
  const TossBadgeWrapper({
    super.key,
    required this.child,
    required this.badge,
    this.alignment = Alignment.topRight,
    this.offset = Offset.zero,
  });

  final Widget child;
  final Widget badge;
  final Alignment alignment;
  final Offset offset;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: alignment == Alignment.topRight || alignment == Alignment.topLeft
              ? offset.dy
              : null,
          bottom: alignment == Alignment.bottomRight ||
                  alignment == Alignment.bottomLeft
              ? offset.dy
              : null,
          right:
              alignment == Alignment.topRight || alignment == Alignment.bottomRight
                  ? offset.dx
                  : null,
          left: alignment == Alignment.topLeft || alignment == Alignment.bottomLeft
              ? offset.dx
              : null,
          child: badge,
        ),
      ],
    );
  }
}
