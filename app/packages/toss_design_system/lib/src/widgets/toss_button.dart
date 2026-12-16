import 'package:material_ui/material_ui.dart';
import '../colors/toss_colors.dart';
import '../colors/toss_adaptive_colors.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import 'toss_radius.dart';
import 'toss_spacing.dart';

/// 버튼 변형 타입 (내부 사용)
enum _TossButtonVariant {
  custom,
  primary,
  secondary,
  danger,
  ghost,
  outlined,
  primaryWeak,
  dangerWeak,
  small,
  icon,
}

/// 토스 스타일 버튼
///
/// 다크모드를 지원하며, context.tossColors를 통해 적응형 색상을 사용합니다.
/// 각 변형(primary, secondary 등)은 테마에 맞게 자동으로 색상이 조정됩니다.
///
/// ```dart
/// TossButton.primary(
///   onPressed: () {},
///   child: Text('확인'),
/// )
///
/// TossButton.secondary(
///   onPressed: () {},
///   child: Text('취소'),
/// )
/// ```
class TossButton extends StatefulWidget {
  /// 커스텀 버튼 (직접 색상 지정)
  const TossButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.backgroundColor,
    this.foregroundColor,
    this.pressedBackgroundColor,
    this.disabledBackgroundColor,
    this.disabledForegroundColor,
    this.borderColor,
    this.padding,
    this.borderRadius,
    this.width,
    this.height,
    this.isLoading = false,
    this.isDisabled = false,
  }) : _variant = _TossButtonVariant.custom;

  /// Primary 버튼 (파란색 배경)
  const TossButton.primary({
    super.key,
    required this.onPressed,
    required this.child,
    this.padding,
    this.borderRadius,
    this.width,
    this.height,
    this.isLoading = false,
    this.isDisabled = false,
  })  : _variant = _TossButtonVariant.primary,
        backgroundColor = null,
        foregroundColor = null,
        pressedBackgroundColor = null,
        disabledBackgroundColor = null,
        disabledForegroundColor = null,
        borderColor = null;

  /// Secondary 버튼 (회색 배경)
  const TossButton.secondary({
    super.key,
    required this.onPressed,
    required this.child,
    this.padding,
    this.borderRadius,
    this.width,
    this.height,
    this.isLoading = false,
    this.isDisabled = false,
  })  : _variant = _TossButtonVariant.secondary,
        backgroundColor = null,
        foregroundColor = null,
        pressedBackgroundColor = null,
        disabledBackgroundColor = null,
        disabledForegroundColor = null,
        borderColor = null;

  /// Danger 버튼 (빨간색 배경)
  const TossButton.danger({
    super.key,
    required this.onPressed,
    required this.child,
    this.padding,
    this.borderRadius,
    this.width,
    this.height,
    this.isLoading = false,
    this.isDisabled = false,
  })  : _variant = _TossButtonVariant.danger,
        backgroundColor = null,
        foregroundColor = null,
        pressedBackgroundColor = null,
        disabledBackgroundColor = null,
        disabledForegroundColor = null,
        borderColor = null;

  /// Ghost 버튼 (투명 배경)
  const TossButton.ghost({
    super.key,
    required this.onPressed,
    required this.child,
    this.foregroundColor,
    this.padding,
    this.borderRadius,
    this.width,
    this.height,
    this.isLoading = false,
    this.isDisabled = false,
  })  : _variant = _TossButtonVariant.ghost,
        backgroundColor = null,
        pressedBackgroundColor = null,
        disabledBackgroundColor = null,
        disabledForegroundColor = null,
        borderColor = null;

  /// Outlined 버튼 (테두리)
  const TossButton.outlined({
    super.key,
    required this.onPressed,
    required this.child,
    this.foregroundColor,
    this.borderColor,
    this.padding,
    this.borderRadius,
    this.width,
    this.height,
    this.isLoading = false,
    this.isDisabled = false,
  })  : _variant = _TossButtonVariant.outlined,
        backgroundColor = null,
        pressedBackgroundColor = null,
        disabledBackgroundColor = null,
        disabledForegroundColor = null;

  /// Primary Weak 버튼 (연한 파란색 배경)
  const TossButton.primaryWeak({
    super.key,
    required this.onPressed,
    required this.child,
    this.padding,
    this.borderRadius,
    this.width,
    this.height,
    this.isLoading = false,
    this.isDisabled = false,
  })  : _variant = _TossButtonVariant.primaryWeak,
        backgroundColor = null,
        foregroundColor = null,
        pressedBackgroundColor = null,
        disabledBackgroundColor = null,
        disabledForegroundColor = null,
        borderColor = null;

  /// Danger Weak 버튼 (연한 빨간색 배경)
  const TossButton.dangerWeak({
    super.key,
    required this.onPressed,
    required this.child,
    this.padding,
    this.borderRadius,
    this.width,
    this.height,
    this.isLoading = false,
    this.isDisabled = false,
  })  : _variant = _TossButtonVariant.dangerWeak,
        backgroundColor = null,
        foregroundColor = null,
        pressedBackgroundColor = null,
        disabledBackgroundColor = null,
        disabledForegroundColor = null,
        borderColor = null;

  /// Small 버튼 (작은 사이즈)
  const TossButton.small({
    super.key,
    required this.onPressed,
    required this.child,
    this.backgroundColor,
    this.foregroundColor,
    this.borderRadius,
    this.isLoading = false,
    this.isDisabled = false,
  })  : _variant = _TossButtonVariant.small,
        pressedBackgroundColor = null,
        disabledBackgroundColor = null,
        disabledForegroundColor = null,
        borderColor = null,
        padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        width = null,
        height = 36;

  /// Icon 버튼 (정사각형)
  const TossButton.icon({
    super.key,
    required this.onPressed,
    required Widget icon,
    this.backgroundColor,
    this.foregroundColor,
    double size = 48,
    this.isLoading = false,
    this.isDisabled = false,
  })  : _variant = _TossButtonVariant.icon,
        child = icon,
        pressedBackgroundColor = null,
        disabledBackgroundColor = null,
        disabledForegroundColor = null,
        borderColor = null,
        padding = EdgeInsets.zero,
        borderRadius = null,
        width = size,
        height = size;

  final VoidCallback? onPressed;
  final Widget child;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? pressedBackgroundColor;
  final Color? disabledBackgroundColor;
  final Color? disabledForegroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final BorderRadiusGeometry? borderRadius;
  final double? width;
  final double? height;
  final bool isLoading;
  final bool isDisabled;
  final _TossButtonVariant _variant;

  @override
  State<TossButton> createState() => _TossButtonState();
}

/// 버튼 색상 해석 결과
class _ResolvedButtonColors {
  const _ResolvedButtonColors({
    this.background,
    this.foreground,
    this.pressedBackground,
    this.disabledBackground,
    this.disabledForeground,
    this.border,
  });

  final Color? background;
  final Color? foreground;
  final Color? pressedBackground;
  final Color? disabledBackground;
  final Color? disabledForeground;
  final Color? border;
}

class _TossButtonState extends State<TossButton> {
  bool _isPressed = false;

  bool get _isEnabled =>
      !widget.isDisabled && !widget.isLoading && widget.onPressed != null;

  /// 변형 타입과 테마에 따라 적응형 색상을 해석
  _ResolvedButtonColors _resolveColors(TossAdaptiveColors colors) {
    switch (widget._variant) {
      case _TossButtonVariant.custom:
        return _ResolvedButtonColors(
          background: widget.backgroundColor,
          foreground: widget.foregroundColor,
          pressedBackground:
              widget.pressedBackgroundColor ?? widget.backgroundColor,
          disabledBackground: widget.disabledBackgroundColor ??
              widget.backgroundColor?.withValues(alpha: 0.5),
          disabledForeground: widget.disabledForegroundColor ??
              widget.foregroundColor?.withValues(alpha: 0.5),
          border: widget.borderColor,
        );
      case _TossButtonVariant.primary:
        return _ResolvedButtonColors(
          background: colors.primary,
          foreground: TossColors.white,
          pressedBackground: colors.primary600,
          disabledBackground: colors.primary100,
          disabledForeground: TossColors.white.withValues(alpha: 0.5),
          border: null,
        );
      case _TossButtonVariant.secondary:
        return _ResolvedButtonColors(
          background: colors.grey100,
          foreground: colors.grey700,
          pressedBackground: colors.grey200,
          disabledBackground: colors.grey50,
          disabledForeground: colors.grey400,
          border: null,
        );
      case _TossButtonVariant.danger:
        return _ResolvedButtonColors(
          background: colors.red500,
          foreground: TossColors.white,
          pressedBackground: colors.red600,
          disabledBackground: colors.red100,
          disabledForeground: TossColors.white.withValues(alpha: 0.5),
          border: null,
        );
      case _TossButtonVariant.ghost:
        return _ResolvedButtonColors(
          background: Colors.transparent,
          foreground: widget.foregroundColor ?? colors.primary,
          pressedBackground: colors.greyOpacity100,
          disabledBackground: Colors.transparent,
          disabledForeground: colors.grey400,
          border: null,
        );
      case _TossButtonVariant.outlined:
        return _ResolvedButtonColors(
          background: Colors.transparent,
          foreground: widget.foregroundColor ?? colors.grey700,
          pressedBackground: colors.greyOpacity100,
          disabledBackground: Colors.transparent,
          disabledForeground: colors.grey400,
          border: widget.borderColor ?? colors.grey300,
        );
      case _TossButtonVariant.primaryWeak:
        return _ResolvedButtonColors(
          background: colors.primary50,
          foreground: colors.primary,
          pressedBackground: colors.primary.withValues(alpha: 0.26),
          disabledBackground: colors.primary50.withValues(alpha: 0.5),
          disabledForeground: colors.primary.withValues(alpha: 0.5),
          border: null,
        );
      case _TossButtonVariant.dangerWeak:
        return _ResolvedButtonColors(
          background: colors.red50,
          foreground: colors.red500,
          pressedBackground: colors.red500.withValues(alpha: 0.26),
          disabledBackground: colors.red50.withValues(alpha: 0.5),
          disabledForeground: colors.red500.withValues(alpha: 0.5),
          border: null,
        );
      case _TossButtonVariant.small:
        return _ResolvedButtonColors(
          background: widget.backgroundColor ?? colors.grey100,
          foreground: widget.foregroundColor ?? colors.grey700,
          pressedBackground: colors.grey200,
          disabledBackground: colors.grey50,
          disabledForeground: colors.grey400,
          border: null,
        );
      case _TossButtonVariant.icon:
        return _ResolvedButtonColors(
          background: widget.backgroundColor ?? Colors.transparent,
          foreground: widget.foregroundColor ?? colors.grey700,
          pressedBackground: colors.greyOpacity100,
          disabledBackground: Colors.transparent,
          disabledForeground: colors.grey400,
          border: null,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final resolved = _resolveColors(colors);

    final bgColor = !_isEnabled
        ? resolved.disabledBackground
        : _isPressed
            ? resolved.pressedBackground
            : resolved.background;

    final fgColor = !_isEnabled
        ? resolved.disabledForeground
        : resolved.foreground;

    final borderColor = !_isEnabled
        ? resolved.border?.withValues(alpha: 0.5)
        : resolved.border;

    // 변형별 기본 BorderRadius
    final resolvedBorderRadius = widget.borderRadius ??
        switch (widget._variant) {
          _TossButtonVariant.icon => TossRadius.borderFull,
          _TossButtonVariant.small => TossRadius.borderSm,
          _ => TossRadius.borderMd,
        };

    return GestureDetector(
      onTapDown: _isEnabled ? (_) => setState(() => _isPressed = true) : null,
      onTapUp: _isEnabled ? (_) => setState(() => _isPressed = false) : null,
      onTapCancel: _isEnabled ? () => setState(() => _isPressed = false) : null,
      onTap: _isEnabled ? widget.onPressed : null,
      child: AnimatedContainer(
        duration: TossDuration.fast,
        width: widget.width,
        height: widget.height ?? 56,
        // 높이가 정해져 있으므로 세로 여백은 두지 않는다 (48·52 같은 낮은 버튼에서 글자 아래가 잘리던 문제)
        padding: widget.padding ??
            const EdgeInsets.symmetric(horizontal: TossSpacing.buttonPaddingH),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: resolvedBorderRadius,
          border: borderColor != null
              ? Border.all(color: borderColor, width: 1)
              : null,
        ),
        child: Center(
          child: widget.isLoading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(fgColor),
                  ),
                )
              : DefaultTextStyle(
                  style: TossTextStyle.t6(
                    color: fgColor,
                    weight: TossFontWeight.bold,
                  ),
                  child: IconTheme(
                    data: IconThemeData(color: fgColor, size: 20),
                    child: widget.child,
                  ),
                ),
        ),
      ),
    );
  }
}
