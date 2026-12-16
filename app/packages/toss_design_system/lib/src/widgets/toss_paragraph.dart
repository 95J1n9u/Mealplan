import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';

/// 문단 정렬
enum TossParagraphAlign {
  /// 왼쪽
  left,

  /// 가운데
  center,

  /// 오른쪽
  right,

  /// 양쪽
  justify,
}

/// 토스 스타일 문단
///
/// 스타일이 적용된 텍스트 문단 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossParagraph(
///   text: '토스는 금융을 더 쉽게 만듭니다.',
/// )
///
/// TossParagraph.title(
///   text: '오늘의 소비',
///   subtitle: '어제보다 12% 절약했어요',
/// )
/// ```
class TossParagraph extends StatelessWidget {
  const TossParagraph({
    super.key,
    required this.text,
    this.textStyle,
    this.color,
    this.align = TossParagraphAlign.left,
    this.maxLines,
    this.overflow = TextOverflow.clip,
    this.selectable = false,
    this.lineHeight = 1.6,
  });

  /// 제목 스타일
  factory TossParagraph.title({
    Key? key,
    required String text,
    String? subtitle,
    TossParagraphAlign align = TossParagraphAlign.left,
  }) {
    return _TossParagraphTitle(
      key: key,
      text: text,
      subtitle: subtitle,
      align: align,
    );
  }

  /// 본문 스타일
  factory TossParagraph.body({
    Key? key,
    required String text,
    TossParagraphAlign align = TossParagraphAlign.left,
    int? maxLines,
    bool selectable = false,
  }) {
    return TossParagraph(
      key: key,
      text: text,
      align: align,
      maxLines: maxLines,
      selectable: selectable,
    );
  }

  /// 캡션 스타일
  factory TossParagraph.caption({
    Key? key,
    required String text,
    TossParagraphAlign align = TossParagraphAlign.left,
  }) {
    return _TossParagraphCaption(
      key: key,
      text: text,
      align: align,
    );
  }

  /// 인용문 스타일
  factory TossParagraph.quote({
    Key? key,
    required String text,
    String? author,
    TossParagraphAlign align = TossParagraphAlign.left,
  }) {
    return _TossParagraphQuote(
      key: key,
      text: text,
      author: author,
      align: align,
    );
  }

  /// 텍스트
  final String text;

  /// 텍스트 스타일
  final TextStyle? textStyle;

  /// 텍스트 색상
  final Color? color;

  /// 정렬
  final TossParagraphAlign align;

  /// 최대 줄 수
  final int? maxLines;

  /// 오버플로우
  final TextOverflow overflow;

  /// 선택 가능
  final bool selectable;

  /// 줄 높이
  final double lineHeight;

  TextAlign _getTextAlign() {
    switch (align) {
      case TossParagraphAlign.center:
        return TextAlign.center;
      case TossParagraphAlign.right:
        return TextAlign.right;
      case TossParagraphAlign.justify:
        return TextAlign.justify;
      default:
        return TextAlign.left;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final style = textStyle ??
        TossTextStyle.body(
          color: color ?? colors.grey900,
        ).copyWith(height: lineHeight);

    if (selectable) {
      return SelectableText(
        text,
        style: style,
        textAlign: _getTextAlign(),
        maxLines: maxLines,
      );
    }

    return Text(
      text,
      style: style,
      textAlign: _getTextAlign(),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}

/// 제목 문단
class _TossParagraphTitle extends TossParagraph {
  const _TossParagraphTitle({
    super.key,
    required super.text,
    this.subtitle,
    super.align,
  });

  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      crossAxisAlignment: _getCrossAxisAlignment(),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: TossTextStyle.t3(
            color: colors.grey900,
            weight: TossFontWeight.bold,
          ),
          textAlign: _getTextAlign(),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: TossSpacing.xs),
          Text(
            subtitle!,
            style: TossTextStyle.body(color: colors.grey500),
            textAlign: _getTextAlign(),
          ),
        ],
      ],
    );
  }

  CrossAxisAlignment _getCrossAxisAlignment() {
    switch (align) {
      case TossParagraphAlign.center:
        return CrossAxisAlignment.center;
      case TossParagraphAlign.right:
        return CrossAxisAlignment.end;
      default:
        return CrossAxisAlignment.start;
    }
  }
}

/// 캡션 문단
class _TossParagraphCaption extends TossParagraph {
  const _TossParagraphCaption({
    super.key,
    required super.text,
    super.align,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Text(
      text,
      style: TossTextStyle.caption(color: colors.grey500),
      textAlign: _getTextAlign(),
    );
  }
}

/// 인용문 문단
class _TossParagraphQuote extends TossParagraph {
  const _TossParagraphQuote({
    super.key,
    required super.text,
    this.author,
    super.align,
  });

  final String? author;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      padding: const EdgeInsets.only(left: TossSpacing.md),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: colors.primary,
            width: 3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: TossTextStyle.body(
              color: colors.grey700,
            ).copyWith(
              fontStyle: FontStyle.italic,
              height: 1.6,
            ),
            textAlign: _getTextAlign(),
          ),
          if (author != null) ...[
            const SizedBox(height: TossSpacing.sm),
            Text(
              '— $author',
              style: TossTextStyle.caption(
                color: colors.grey500,
                weight: TossFontWeight.medium,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 리치 텍스트 문단
class TossRichParagraph extends StatelessWidget {
  const TossRichParagraph({
    super.key,
    required this.children,
    this.align = TossParagraphAlign.left,
    this.lineHeight = 1.6,
  });

  /// 텍스트 스팬들
  final List<TossTextSpan> children;

  /// 정렬
  final TossParagraphAlign align;

  /// 줄 높이
  final double lineHeight;

  TextAlign _getTextAlign() {
    switch (align) {
      case TossParagraphAlign.center:
        return TextAlign.center;
      case TossParagraphAlign.right:
        return TextAlign.right;
      case TossParagraphAlign.justify:
        return TextAlign.justify;
      default:
        return TextAlign.left;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return RichText(
      textAlign: _getTextAlign(),
      text: TextSpan(
        style: TossTextStyle.body(color: colors.grey900).copyWith(height: lineHeight),
        children: children.map((span) => span.build(context)).toList(),
      ),
    );
  }
}

/// 텍스트 스팬
class TossTextSpan {
  const TossTextSpan({
    required this.text,
    this.style,
    this.color,
    this.weight,
    this.onTap,
    this.isLink = false,
  });

  /// 일반 텍스트
  factory TossTextSpan.text(String text) {
    return TossTextSpan(text: text);
  }

  /// 볼드 텍스트
  factory TossTextSpan.bold(String text) {
    return TossTextSpan(text: text, weight: TossFontWeight.bold);
  }

  /// 링크 텍스트
  factory TossTextSpan.link({
    required String text,
    required VoidCallback onTap,
  }) {
    return TossTextSpan(text: text, onTap: onTap, isLink: true);
  }

  /// 강조 텍스트
  factory TossTextSpan.highlight(String text, {Color? color}) {
    return TossTextSpan(text: text, color: color);
  }

  /// 텍스트
  final String text;

  /// 스타일
  final TextStyle? style;

  /// 색상
  final Color? color;

  /// 굵기
  final FontWeight? weight;

  /// 탭 콜백
  final VoidCallback? onTap;

  /// 링크 여부
  final bool isLink;

  TextSpan build(BuildContext context) {
    final colors = context.tossColors;

    TextStyle effectiveStyle = style ?? TossTextStyle.body(color: colors.grey900);

    if (color != null) {
      effectiveStyle = effectiveStyle.copyWith(color: color);
    }

    if (weight != null) {
      effectiveStyle = effectiveStyle.copyWith(fontWeight: weight);
    }

    if (isLink) {
      effectiveStyle = effectiveStyle.copyWith(
        color: colors.primary,
        decoration: TextDecoration.underline,
      );
    }

    return TextSpan(
      text: text,
      style: effectiveStyle,
      recognizer: onTap != null ? (TapGestureRecognizer()..onTap = onTap) : null,
    );
  }
}

/// 읽기 시간 표시
class TossReadingTime extends StatelessWidget {
  const TossReadingTime({
    super.key,
    required this.text,
    this.wordsPerMinute = 200,
  });

  /// 본문 텍스트
  final String text;

  /// 분당 단어 수
  final int wordsPerMinute;

  int _calculateReadingTime() {
    final wordCount = text.split(RegExp(r'\s+')).length;
    final minutes = (wordCount / wordsPerMinute).ceil();
    return minutes < 1 ? 1 : minutes;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final minutes = _calculateReadingTime();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.schedule,
          size: 14,
          color: colors.grey400,
        ),
        const SizedBox(width: 4),
        Text(
          '$minutes분',
          style: TossTextStyle.caption(color: colors.grey500),
        ),
      ],
    );
  }
}
