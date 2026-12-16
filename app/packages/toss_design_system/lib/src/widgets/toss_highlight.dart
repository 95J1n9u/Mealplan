import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 하이라이트 스타일
enum TossHighlightStyle {
  /// 배경 하이라이트
  background,

  /// 밑줄 하이라이트
  underline,

  /// 마커 하이라이트
  marker,

  /// 그라데이션 하이라이트
  gradient,
}

/// 하이라이트 색상
enum TossHighlightColor {
  /// 파란색
  blue,

  /// 노란색
  yellow,

  /// 초록색
  green,

  /// 빨간색
  red,

  /// 주황색
  orange,

  /// 보라색
  purple,
}

/// 토스 스타일 하이라이트
///
/// 텍스트를 강조하는 하이라이트 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossHighlight(
///   text: '무료',
///   color: TossHighlightColor.blue,
/// )
///
/// TossHighlight.marker(
///   text: '중요한 내용',
///   color: TossHighlightColor.yellow,
/// )
/// ```
class TossHighlight extends StatelessWidget {
  const TossHighlight({
    super.key,
    required this.text,
    this.style = TossHighlightStyle.background,
    this.color = TossHighlightColor.blue,
    this.textStyle,
    this.padding,
  });

  /// 마커 스타일
  factory TossHighlight.marker({
    Key? key,
    required String text,
    TossHighlightColor color = TossHighlightColor.yellow,
    TextStyle? textStyle,
  }) {
    return TossHighlight(
      key: key,
      text: text,
      style: TossHighlightStyle.marker,
      color: color,
      textStyle: textStyle,
    );
  }

  /// 밑줄 스타일
  factory TossHighlight.underline({
    Key? key,
    required String text,
    TossHighlightColor color = TossHighlightColor.blue,
    TextStyle? textStyle,
  }) {
    return TossHighlight(
      key: key,
      text: text,
      style: TossHighlightStyle.underline,
      color: color,
      textStyle: textStyle,
    );
  }

  /// 그라데이션 스타일
  factory TossHighlight.gradient({
    Key? key,
    required String text,
    TossHighlightColor color = TossHighlightColor.blue,
    TextStyle? textStyle,
  }) {
    return TossHighlight(
      key: key,
      text: text,
      style: TossHighlightStyle.gradient,
      color: color,
      textStyle: textStyle,
    );
  }

  /// 텍스트
  final String text;

  /// 스타일
  final TossHighlightStyle style;

  /// 색상
  final TossHighlightColor color;

  /// 텍스트 스타일
  final TextStyle? textStyle;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  Color _getHighlightColor(BuildContext context) {
    final colors = context.tossColors;
    switch (color) {
      case TossHighlightColor.blue:
        return colors.primary;
      case TossHighlightColor.yellow:
        return colors.orange500;
      case TossHighlightColor.green:
        return colors.green500;
      case TossHighlightColor.red:
        return colors.red500;
      case TossHighlightColor.orange:
        return colors.orange500;
      case TossHighlightColor.purple:
        return const Color(0xFF9B59B6);
    }
  }

  Color _getLightColor(BuildContext context) {
    final baseColor = _getHighlightColor(context);
    return baseColor.withValues(alpha: 0.15);
  }

  @override
  Widget build(BuildContext context) {
    final highlightColor = _getHighlightColor(context);

    switch (style) {
      case TossHighlightStyle.underline:
        return _buildUnderlineHighlight(context, highlightColor);
      case TossHighlightStyle.marker:
        return _buildMarkerHighlight(context, highlightColor);
      case TossHighlightStyle.gradient:
        return _buildGradientHighlight(context, highlightColor);
      default:
        return _buildBackgroundHighlight(context, highlightColor);
    }
  }

  Widget _buildBackgroundHighlight(BuildContext context, Color highlightColor) {
    return Container(
      padding: padding ??
          const EdgeInsets.symmetric(
            horizontal: TossSpacing.xs,
            vertical: 2,
          ),
      decoration: BoxDecoration(
        color: _getLightColor(context),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: textStyle ??
            TossTextStyle.body(
              color: highlightColor,
              weight: TossFontWeight.bold,
            ),
      ),
    );
  }

  Widget _buildUnderlineHighlight(BuildContext context, Color highlightColor) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: highlightColor,
            width: 2,
          ),
        ),
      ),
      child: Text(
        text,
        style: textStyle ??
            TossTextStyle.body(
              color: highlightColor,
              weight: TossFontWeight.bold,
            ),
      ),
    );
  }

  Widget _buildMarkerHighlight(BuildContext context, Color highlightColor) {
    return Stack(
      children: [
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            height: 10,
            color: highlightColor.withValues(alpha: 0.3),
          ),
        ),
        Text(
          text,
          style: textStyle ??
              TossTextStyle.body(
                color: context.tossColors.grey900,
                weight: TossFontWeight.bold,
              ),
        ),
      ],
    );
  }

  Widget _buildGradientHighlight(BuildContext context, Color highlightColor) {
    return ShaderMask(
      shaderCallback: (bounds) {
        return LinearGradient(
          colors: [
            highlightColor,
            highlightColor.withValues(alpha: 0.6),
          ],
        ).createShader(bounds);
      },
      child: Text(
        text,
        style: textStyle ??
            TossTextStyle.body(
              color: Colors.white,
              weight: TossFontWeight.bold,
            ),
      ),
    );
  }
}

/// 인라인 하이라이트 텍스트
class TossHighlightText extends StatelessWidget {
  const TossHighlightText({
    super.key,
    required this.text,
    required this.highlights,
    this.baseStyle,
    this.highlightStyle,
    this.highlightColor,
  });

  /// 전체 텍스트
  final String text;

  /// 하이라이트할 단어들
  final List<String> highlights;

  /// 기본 텍스트 스타일
  final TextStyle? baseStyle;

  /// 하이라이트 텍스트 스타일
  final TextStyle? highlightStyle;

  /// 하이라이트 배경 색상
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final defaultBaseStyle = baseStyle ?? TossTextStyle.body(color: colors.grey900);
    final defaultHighlightStyle = highlightStyle ??
        TossTextStyle.body(
          color: colors.primary,
          weight: TossFontWeight.bold,
        );
    final bgColor = highlightColor ?? colors.primary.withValues(alpha: 0.1);

    List<TextSpan> spans = [];
    String remaining = text;

    while (remaining.isNotEmpty) {
      int earliestIndex = remaining.length;
      String? foundHighlight;

      for (final highlight in highlights) {
        final index = remaining.toLowerCase().indexOf(highlight.toLowerCase());
        if (index != -1 && index < earliestIndex) {
          earliestIndex = index;
          foundHighlight = highlight;
        }
      }

      if (foundHighlight != null && earliestIndex < remaining.length) {
        // 하이라이트 전 텍스트
        if (earliestIndex > 0) {
          spans.add(TextSpan(
            text: remaining.substring(0, earliestIndex),
            style: defaultBaseStyle,
          ));
        }

        // 하이라이트 텍스트
        final matchedText = remaining.substring(
          earliestIndex,
          earliestIndex + foundHighlight.length,
        );
        spans.add(TextSpan(
          text: matchedText,
          style: defaultHighlightStyle.copyWith(
            backgroundColor: bgColor,
          ),
        ));

        remaining = remaining.substring(earliestIndex + foundHighlight.length);
      } else {
        // 나머지 텍스트
        spans.add(TextSpan(
          text: remaining,
          style: defaultBaseStyle,
        ));
        break;
      }
    }

    return RichText(
      text: TextSpan(children: spans),
    );
  }
}

/// 키워드 뱃지
class TossKeywordBadge extends StatelessWidget {
  const TossKeywordBadge({
    super.key,
    required this.text,
    this.color = TossHighlightColor.blue,
    this.onTap,
    this.removable = false,
    this.onRemove,
  });

  /// 텍스트
  final String text;

  /// 색상
  final TossHighlightColor color;

  /// 탭 콜백
  final VoidCallback? onTap;

  /// 삭제 가능 여부
  final bool removable;

  /// 삭제 콜백
  final VoidCallback? onRemove;

  Color _getColor(BuildContext context) {
    final colors = context.tossColors;
    switch (color) {
      case TossHighlightColor.blue:
        return colors.primary;
      case TossHighlightColor.yellow:
        return colors.orange500;
      case TossHighlightColor.green:
        return colors.green500;
      case TossHighlightColor.red:
        return colors.red500;
      case TossHighlightColor.orange:
        return colors.orange500;
      case TossHighlightColor.purple:
        return const Color(0xFF9B59B6);
    }
  }

  @override
  Widget build(BuildContext context) {
    final badgeColor = _getColor(context);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.only(
          left: TossSpacing.sm,
          right: removable ? TossSpacing.xs : TossSpacing.sm,
          top: TossSpacing.xs,
          bottom: TossSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: badgeColor.withValues(alpha: 0.1),
          borderRadius: TossRadius.borderSm,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: TossTextStyle.caption(
                color: badgeColor,
                weight: TossFontWeight.medium,
              ),
            ),
            if (removable) ...[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onRemove,
                child: Icon(
                  Icons.close,
                  size: 14,
                  color: badgeColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
