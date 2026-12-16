import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import 'toss_spacing.dart';

/// 토스 스타일 구분선
///
/// 토스 디자인 시스템의 hairline border 색상이 적용된 Divider입니다.
///
/// ```dart
/// TossDivider()
/// TossDivider.thick()
/// TossDivider.withPadding()
/// ```
class TossDivider extends StatelessWidget {
  const TossDivider({
    super.key,
    this.height,
    this.thickness,
    this.indent,
    this.endIndent,
    this.color,
  });

  /// 두꺼운 구분선 (8px 높이의 회색 영역)
  const factory TossDivider.thick({
    Key? key,
    double? height,
    Color? color,
  }) = _ThickTossDivider;

  /// 패딩이 있는 구분선
  const factory TossDivider.withPadding({
    Key? key,
    double? thickness,
    double horizontalPadding,
    Color? color,
  }) = _PaddedTossDivider;

  final double? height;
  final double? thickness;
  final double? indent;
  final double? endIndent;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Divider(
      height: height ?? 0.5,
      thickness: thickness ?? 0.5,
      indent: indent ?? 0,
      endIndent: endIndent ?? 0,
      color: color ?? colors.hairlineBorder,
    );
  }
}

/// 두꺼운 TossDivider
class _ThickTossDivider extends TossDivider {
  const _ThickTossDivider({
    super.key,
    super.height = 8,
    super.color,
  }) : super(thickness: 8);

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      height: height ?? 8,
      color: color ?? colors.greyBackground,
    );
  }
}

/// 패딩이 있는 TossDivider
class _PaddedTossDivider extends TossDivider {
  const _PaddedTossDivider({
    super.key,
    super.thickness,
    this.horizontalPadding = TossSpacing.md,
    super.color,
  });

  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Divider(
      height: 0.5,
      thickness: thickness ?? 0.5,
      indent: horizontalPadding,
      endIndent: horizontalPadding,
      color: color ?? colors.hairlineBorder,
    );
  }
}

/// Sliver용 Divider
class SliverTossDivider extends StatelessWidget {
  const SliverTossDivider({
    super.key,
    this.thickness,
    this.indent,
    this.endIndent,
  });

  final double? thickness;
  final double? indent;
  final double? endIndent;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: TossDivider(
        thickness: thickness,
        indent: indent,
        endIndent: endIndent,
      ),
    );
  }
}

/// 두꺼운 Sliver Divider
class SliverTossDividerThick extends StatelessWidget {
  const SliverTossDividerThick({
    super.key,
    this.height = 8,
  });

  final double height;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: TossDivider.thick(height: height),
    );
  }
}
