import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../colors/toss_adaptive_colors.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 구분선 두께
enum TossBorderThickness {
  /// 얇은 (1px)
  thin,

  /// 기본 (4px)
  normal,

  /// 두꺼운 (8px)
  thick,

  /// 섹션 구분 (12px)
  section,
}

/// 토스 스타일 구분선
///
/// 콘텐츠를 시각적으로 구분하는 구분선 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// // 기본 구분선 (얇은)
/// TossBorder()
///
/// // 섹션 구분선 (두꺼운)
/// TossBorder.section()
///
/// // 인셋 구분선 (들여쓰기)
/// TossBorder.inset(indent: 16)
///
/// // 컬러 구분선
/// TossBorder.colored(color: TossColors.blue500)
/// ```
class TossBorder extends StatelessWidget {
  const TossBorder({
    super.key,
    this.thickness = TossBorderThickness.thin,
    this.color,
    this.indent = 0,
    this.endIndent = 0,
    this.margin,
  });

  /// 섹션 구분선 (두꺼운 회색 배경)
  factory TossBorder.section({
    Key? key,
    EdgeInsetsGeometry? margin,
  }) {
    return TossBorder(
      key: key,
      thickness: TossBorderThickness.section,
      margin: margin,
    );
  }

  /// 인셋 구분선 (들여쓰기)
  factory TossBorder.inset({
    Key? key,
    double indent = TossSpacing.md,
    double endIndent = 0,
    EdgeInsetsGeometry? margin,
  }) {
    return TossBorder(
      key: key,
      thickness: TossBorderThickness.thin,
      indent: indent,
      endIndent: endIndent,
      margin: margin,
    );
  }

  /// 양쪽 인셋 구분선
  factory TossBorder.insetBoth({
    Key? key,
    double indent = TossSpacing.md,
    EdgeInsetsGeometry? margin,
  }) {
    return TossBorder(
      key: key,
      thickness: TossBorderThickness.thin,
      indent: indent,
      endIndent: indent,
      margin: margin,
    );
  }

  /// 컬러 구분선
  factory TossBorder.colored({
    Key? key,
    required Color color,
    TossBorderThickness thickness = TossBorderThickness.normal,
    EdgeInsetsGeometry? margin,
  }) {
    return TossBorder(
      key: key,
      thickness: thickness,
      color: color,
      margin: margin,
    );
  }

  /// 두께
  final TossBorderThickness thickness;

  /// 색상
  final Color? color;

  /// 시작 들여쓰기
  final double indent;

  /// 끝 들여쓰기
  final double endIndent;

  /// 마진
  final EdgeInsetsGeometry? margin;

  double _getThickness() {
    switch (thickness) {
      case TossBorderThickness.thin:
        return 1;
      case TossBorderThickness.normal:
        return 4;
      case TossBorderThickness.thick:
        return 8;
      case TossBorderThickness.section:
        return 12;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final height = _getThickness();

    Color borderColor;
    if (color != null) {
      borderColor = color!;
    } else if (thickness == TossBorderThickness.thin) {
      borderColor = colors.grey100;
    } else {
      borderColor = colors.grey50;
    }

    return Container(
      margin: margin,
      child: Container(
        height: height,
        margin: EdgeInsets.only(left: indent, right: endIndent),
        color: borderColor,
      ),
    );
  }
}

/// 토스 스타일 박스 보더
///
/// 컨테이너에 테두리를 적용하는 래퍼 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossBoxBorder(
///   child: Padding(
///     padding: EdgeInsets.all(16),
///     child: Text('테두리가 있는 콘텐츠'),
///   ),
/// )
///
/// TossBoxBorder.rounded(
///   borderRadius: BorderRadius.circular(16),
///   child: content,
/// )
/// ```
class TossBoxBorder extends StatelessWidget {
  const TossBoxBorder({
    super.key,
    required this.child,
    this.color,
    this.width = 1,
    this.borderRadius,
    this.backgroundColor,
    this.padding,
    this.margin,
  });

  /// 둥근 테두리
  factory TossBoxBorder.rounded({
    Key? key,
    required Widget child,
    Color? color,
    double width = 1,
    BorderRadius? borderRadius,
    Color? backgroundColor,
    EdgeInsetsGeometry? padding,
    EdgeInsetsGeometry? margin,
  }) {
    return TossBoxBorder(
      key: key,
      color: color,
      width: width,
      borderRadius: borderRadius ?? TossRadius.borderMd,
      backgroundColor: backgroundColor,
      padding: padding,
      margin: margin,
      child: child,
    );
  }

  /// 카드 스타일 테두리
  factory TossBoxBorder.card({
    Key? key,
    required Widget child,
    Color? backgroundColor,
    EdgeInsetsGeometry? padding,
    EdgeInsetsGeometry? margin,
  }) {
    return TossBoxBorder(
      key: key,
      borderRadius: TossRadius.borderMd,
      backgroundColor: backgroundColor,
      padding: padding ?? const EdgeInsets.all(TossSpacing.md),
      margin: margin,
      child: child,
    );
  }

  /// 자식 위젯
  final Widget child;

  /// 테두리 색상
  final Color? color;

  /// 테두리 두께
  final double width;

  /// 모서리 둥글기
  final BorderRadius? borderRadius;

  /// 배경색
  final Color? backgroundColor;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 마진
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: borderRadius,
        border: Border.all(
          color: color ?? colors.grey200,
          width: width,
        ),
      ),
      child: child,
    );
  }
}

/// 토스 스타일 그림자 박스
///
/// 그림자 효과가 있는 컨테이너입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossShadowBox(
///   child: content,
/// )
///
/// TossShadowBox.elevated(
///   elevation: 2,
///   child: content,
/// )
/// ```
class TossShadowBox extends StatelessWidget {
  const TossShadowBox({
    super.key,
    required this.child,
    this.elevation = 1,
    this.borderRadius,
    this.backgroundColor,
    this.padding,
    this.margin,
  });

  /// 높은 그림자
  factory TossShadowBox.elevated({
    Key? key,
    required Widget child,
    int elevation = 2,
    BorderRadius? borderRadius,
    Color? backgroundColor,
    EdgeInsetsGeometry? padding,
    EdgeInsetsGeometry? margin,
  }) {
    return TossShadowBox(
      key: key,
      elevation: elevation,
      borderRadius: borderRadius ?? TossRadius.borderLg,
      backgroundColor: backgroundColor,
      padding: padding,
      margin: margin,
      child: child,
    );
  }

  /// 자식 위젯
  final Widget child;

  /// 그림자 높이 (1-3)
  final int elevation;

  /// 모서리 둥글기
  final BorderRadius? borderRadius;

  /// 배경색
  final Color? backgroundColor;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 마진
  final EdgeInsetsGeometry? margin;

  List<BoxShadow> _getShadow(TossAdaptiveColors colors) {
    switch (elevation) {
      case 1:
        return [
          BoxShadow(
            color: colors.grey900.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ];
      case 2:
        return [
          BoxShadow(
            color: colors.grey900.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ];
      case 3:
        return [
          BoxShadow(
            color: colors.grey900.withValues(alpha: 0.16),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ];
      default:
        return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? colors.floatBackground,
        borderRadius: borderRadius ?? TossRadius.borderMd,
        boxShadow: _getShadow(colors),
      ),
      child: child,
    );
  }
}

/// 토스 스타일 카드
///
/// 콘텐츠를 감싸는 카드 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossCard(
///   child: Column(
///     children: [
///       Text('카드 제목'),
///       Text('카드 내용'),
///     ],
///   ),
/// )
/// ```
class TossCard extends StatelessWidget {
  const TossCard({
    super.key,
    required this.child,
    this.backgroundColor,
    this.borderRadius,
    this.border,
    this.shadow = true,
    this.padding,
    this.margin,
    this.onTap,
  });

  /// 자식 위젯
  final Widget child;

  /// 배경색
  final Color? backgroundColor;

  /// 모서리 둥글기
  final BorderRadius? borderRadius;

  /// 테두리
  final Border? border;

  /// 그림자 표시
  final bool shadow;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 마진
  final EdgeInsetsGeometry? margin;

  /// 탭 콜백
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    final card = Container(
      margin: margin,
      padding: padding ?? const EdgeInsets.all(TossSpacing.md),
      decoration: BoxDecoration(
        color: backgroundColor ?? colors.floatBackground,
        borderRadius: borderRadius ?? TossRadius.borderMd,
        border: border,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: colors.grey900.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: child,
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: card,
      );
    }

    return card;
  }
}
