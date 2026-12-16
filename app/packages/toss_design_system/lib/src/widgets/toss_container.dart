import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 토스 스타일 컨테이너
///
/// 토스 디자인 시스템의 카드/박스 스타일이 적용된 Container입니다.
///
/// ```dart
/// TossContainer(
///   child: Text('내용'),
/// )
///
/// TossContainer.outlined(
///   child: Text('테두리 스타일'),
/// )
/// ```
class TossContainer extends StatelessWidget {
  const TossContainer({
    super.key,
    this.child,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.color,
    this.borderRadius,
    this.border,
    this.boxShadow,
    this.onTap,
  });

  /// 테두리가 있는 컨테이너
  const factory TossContainer.outlined({
    Key? key,
    Widget? child,
    EdgeInsetsGeometry? padding,
    EdgeInsetsGeometry? margin,
    double? width,
    double? height,
    Color? color,
    BorderRadiusGeometry? borderRadius,
    VoidCallback? onTap,
  }) = _OutlinedTossContainer;

  /// 그림자가 있는 컨테이너 (카드)
  const factory TossContainer.elevated({
    Key? key,
    Widget? child,
    EdgeInsetsGeometry? padding,
    EdgeInsetsGeometry? margin,
    double? width,
    double? height,
    Color? color,
    BorderRadiusGeometry? borderRadius,
    double elevation,
    VoidCallback? onTap,
  }) = _ElevatedTossContainer;

  /// 채워진 컨테이너 (grey background)
  const factory TossContainer.filled({
    Key? key,
    Widget? child,
    EdgeInsetsGeometry? padding,
    EdgeInsetsGeometry? margin,
    double? width,
    double? height,
    BorderRadiusGeometry? borderRadius,
    VoidCallback? onTap,
  }) = _FilledTossContainer;

  final Widget? child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;
  final Color? color;
  final BorderRadiusGeometry? borderRadius;
  final BoxBorder? border;
  final List<BoxShadow>? boxShadow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    Widget container = Container(
      width: width,
      height: height,
      padding: padding ?? const EdgeInsets.all(TossSpacing.md),
      margin: margin,
      decoration: BoxDecoration(
        color: color ?? colors.background,
        borderRadius: borderRadius ?? TossRadius.borderLg,
        border: border,
        boxShadow: boxShadow,
      ),
      child: child,
    );

    if (onTap != null) {
      container = GestureDetector(
        onTap: onTap,
        child: container,
      );
    }

    return container;
  }
}

/// 테두리가 있는 TossContainer
class _OutlinedTossContainer extends TossContainer {
  const _OutlinedTossContainer({
    super.key,
    super.child,
    super.padding,
    super.margin,
    super.width,
    super.height,
    super.color,
    super.borderRadius,
    super.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    Widget container = Container(
      width: width,
      height: height,
      padding: padding ?? const EdgeInsets.all(TossSpacing.md),
      margin: margin,
      decoration: BoxDecoration(
        color: color ?? colors.background,
        borderRadius: borderRadius ?? TossRadius.borderLg,
        border: Border.all(
          color: colors.hairlineBorder,
          width: 1,
        ),
      ),
      child: child,
    );

    if (onTap != null) {
      container = GestureDetector(
        onTap: onTap,
        child: container,
      );
    }

    return container;
  }
}

/// 그림자가 있는 TossContainer
class _ElevatedTossContainer extends TossContainer {
  const _ElevatedTossContainer({
    super.key,
    super.child,
    super.padding,
    super.margin,
    super.width,
    super.height,
    super.color,
    super.borderRadius,
    this.elevation = 2,
    super.onTap,
  });

  final double elevation;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    Widget container = Container(
      width: width,
      height: height,
      padding: padding ?? const EdgeInsets.all(TossSpacing.md),
      margin: margin,
      decoration: BoxDecoration(
        color: color ?? colors.background,
        borderRadius: borderRadius ?? TossRadius.borderLg,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04 * elevation),
            blurRadius: 8 * elevation,
            offset: Offset(0, 2 * elevation),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02 * elevation),
            blurRadius: 4 * elevation,
            offset: Offset(0, 1 * elevation),
          ),
        ],
      ),
      child: child,
    );

    if (onTap != null) {
      container = GestureDetector(
        onTap: onTap,
        child: container,
      );
    }

    return container;
  }
}

/// 채워진 TossContainer
class _FilledTossContainer extends TossContainer {
  const _FilledTossContainer({
    super.key,
    super.child,
    super.padding,
    super.margin,
    super.width,
    super.height,
    super.borderRadius,
    super.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    Widget container = Container(
      width: width,
      height: height,
      padding: padding ?? const EdgeInsets.all(TossSpacing.md),
      margin: margin,
      decoration: BoxDecoration(
        color: colors.greyBackground,
        borderRadius: borderRadius ?? TossRadius.borderLg,
      ),
      child: child,
    );

    if (onTap != null) {
      container = GestureDetector(
        onTap: onTap,
        child: container,
      );
    }

    return container;
  }
}
