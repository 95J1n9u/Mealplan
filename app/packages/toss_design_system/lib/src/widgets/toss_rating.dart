import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';

/// 레이팅 스타일
enum TossRatingStyle {
  /// 별점
  star,

  /// 하트
  heart,

  /// 이모지
  emoji,

  /// 숫자
  numeric,
}

/// 토스 스타일 레이팅
///
/// 별점, 하트, 이모지 등 다양한 평점 입력 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossRating(
///   value: _rating,
///   onChanged: (value) => setState(() => _rating = value),
/// )
///
/// TossRating.heart(
///   value: _likes,
///   maxValue: 5,
///   onChanged: (value) => setState(() => _likes = value),
/// )
/// ```
class TossRating extends StatefulWidget {
  const TossRating({
    super.key,
    required this.value,
    this.onChanged,
    this.maxValue = 5,
    this.style = TossRatingStyle.star,
    this.size = 32,
    this.spacing = 4,
    this.allowHalf = false,
    this.readOnly = false,
    this.activeColor,
    this.inactiveColor,
    this.showValue = false,
    this.label,
  });

  /// 하트 스타일
  factory TossRating.heart({
    Key? key,
    required double value,
    ValueChanged<double>? onChanged,
    int maxValue = 5,
    double size = 32,
    bool readOnly = false,
    bool showValue = false,
  }) {
    return TossRating(
      key: key,
      value: value,
      onChanged: onChanged,
      maxValue: maxValue,
      style: TossRatingStyle.heart,
      size: size,
      readOnly: readOnly,
      showValue: showValue,
    );
  }

  /// 이모지 스타일
  factory TossRating.emoji({
    Key? key,
    required int value,
    ValueChanged<double>? onChanged,
    bool readOnly = false,
    String? label,
  }) {
    return TossRating(
      key: key,
      value: value.toDouble(),
      onChanged: onChanged,
      maxValue: 5,
      style: TossRatingStyle.emoji,
      size: 48,
      spacing: 8,
      readOnly: readOnly,
      label: label,
    );
  }

  /// 숫자 스타일 (1-10)
  factory TossRating.numeric({
    Key? key,
    required int value,
    ValueChanged<double>? onChanged,
    int maxValue = 10,
    bool readOnly = false,
    String? label,
  }) {
    return TossRating(
      key: key,
      value: value.toDouble(),
      onChanged: onChanged,
      maxValue: maxValue,
      style: TossRatingStyle.numeric,
      size: 36,
      spacing: 4,
      readOnly: readOnly,
      label: label,
    );
  }

  /// 현재 값
  final double value;

  /// 값 변경 콜백
  final ValueChanged<double>? onChanged;

  /// 최대 값
  final int maxValue;

  /// 스타일
  final TossRatingStyle style;

  /// 아이콘 크기
  final double size;

  /// 아이콘 간격
  final double spacing;

  /// 반점 허용
  final bool allowHalf;

  /// 읽기 전용
  final bool readOnly;

  /// 활성 색상
  final Color? activeColor;

  /// 비활성 색상
  final Color? inactiveColor;

  /// 값 표시
  final bool showValue;

  /// 레이블
  final String? label;

  @override
  State<TossRating> createState() => _TossRatingState();
}

class _TossRatingState extends State<TossRating> {
  double? _hoverValue;

  static const List<String> _emojis = ['😞', '😕', '😐', '🙂', '😄'];
  static const List<String> _emojiLabels = ['매우 불만족', '불만족', '보통', '만족', '매우 만족'];

  void _handleTap(int index) {
    if (widget.readOnly || widget.onChanged == null) return;

    double newValue;
    if (widget.allowHalf) {
      // 같은 위치를 탭하면 반점으로 전환
      if (widget.value == index + 1) {
        newValue = index + 0.5;
      } else if (widget.value == index + 0.5) {
        newValue = index.toDouble();
      } else {
        newValue = index + 1.0;
      }
    } else {
      newValue = index + 1.0;
    }

    widget.onChanged!(newValue);
    HapticFeedback.lightImpact();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: TossTextStyle.body(
              color: colors.grey700,
              weight: TossFontWeight.medium,
            ),
          ),
          const SizedBox(height: TossSpacing.sm),
        ],
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.style == TossRatingStyle.numeric)
              _buildNumericRating(context)
            else if (widget.style == TossRatingStyle.emoji)
              _buildEmojiRating(context)
            else
              _buildIconRating(context),
            if (widget.showValue && widget.style != TossRatingStyle.emoji) ...[
              const SizedBox(width: TossSpacing.sm),
              Text(
                widget.value.toStringAsFixed(widget.allowHalf ? 1 : 0),
                style: TossTextStyle.t5(
                  color: colors.grey900,
                  weight: TossFontWeight.bold,
                ),
              ),
            ],
          ],
        ),
        if (widget.style == TossRatingStyle.emoji && widget.value > 0) ...[
          const SizedBox(height: TossSpacing.xs),
          Text(
            _emojiLabels[(widget.value - 1).clamp(0, 4).toInt()],
            style: TossTextStyle.caption(
              color: colors.grey500,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildIconRating(BuildContext context) {
    final colors = context.tossColors;
    final activeColor = widget.activeColor ??
        (widget.style == TossRatingStyle.heart ? colors.red500 : colors.orange500);
    final inactiveColor = widget.inactiveColor ?? colors.grey200;

    final displayValue = _hoverValue ?? widget.value;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(widget.maxValue, (index) {
        final fillAmount = (displayValue - index).clamp(0.0, 1.0);

        return GestureDetector(
          onTap: () => _handleTap(index),
          child: MouseRegion(
            onEnter: widget.readOnly ? null : (_) {
              setState(() => _hoverValue = index + 1.0);
            },
            onExit: widget.readOnly ? null : (_) {
              setState(() => _hoverValue = null);
            },
            child: Padding(
              padding: EdgeInsets.only(
                right: index < widget.maxValue - 1 ? widget.spacing : 0,
              ),
              child: AnimatedScale(
                scale: _hoverValue != null && index < _hoverValue! ? 1.1 : 1.0,
                duration: TossDuration.fast,
                curve: TossCurves.ease,
                child: SizedBox(
                  width: widget.size,
                  height: widget.size,
                  child: Stack(
                    children: [
                      // 비활성 아이콘
                      Icon(
                        widget.style == TossRatingStyle.heart
                            ? Icons.favorite
                            : Icons.star,
                        size: widget.size,
                        color: inactiveColor,
                      ),
                      // 활성 아이콘 (클리핑)
                      ClipRect(
                        clipper: _RatingClipper(fillAmount),
                        child: Icon(
                          widget.style == TossRatingStyle.heart
                              ? Icons.favorite
                              : Icons.star,
                          size: widget.size,
                          color: activeColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildEmojiRating(BuildContext context) {
    final colors = context.tossColors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final isSelected = widget.value == index + 1;

        return GestureDetector(
          onTap: () => _handleTap(index),
          child: Padding(
            padding: EdgeInsets.only(
              right: index < 4 ? widget.spacing : 0,
            ),
            child: AnimatedContainer(
              duration: TossDuration.fast,
              curve: TossCurves.ease,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isSelected ? colors.blue50 : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? colors.primary : Colors.transparent,
                  width: 2,
                ),
              ),
              child: AnimatedScale(
                scale: isSelected ? 1.1 : 1.0,
                duration: TossDuration.fast,
                child: Text(
                  _emojis[index],
                  style: TextStyle(fontSize: widget.size - 16),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildNumericRating(BuildContext context) {
    final colors = context.tossColors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(widget.maxValue, (index) {
        final number = index + 1;
        final isSelected = widget.value >= number;

        return GestureDetector(
          onTap: () => _handleTap(index),
          child: Padding(
            padding: EdgeInsets.only(
              right: index < widget.maxValue - 1 ? widget.spacing : 0,
            ),
            child: AnimatedContainer(
              duration: TossDuration.fast,
              curve: TossCurves.ease,
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: isSelected ? colors.primary : colors.grey100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(
                  '$number',
                  style: TossTextStyle.body(
                    color: isSelected ? Colors.white : colors.grey500,
                    weight: TossFontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// 레이팅 클리퍼 (반점 지원)
class _RatingClipper extends CustomClipper<Rect> {
  _RatingClipper(this.fillAmount);

  final double fillAmount;

  @override
  Rect getClip(Size size) {
    return Rect.fromLTWH(0, 0, size.width * fillAmount, size.height);
  }

  @override
  bool shouldReclip(_RatingClipper oldClipper) {
    return oldClipper.fillAmount != fillAmount;
  }
}

/// 평점 표시 (읽기 전용)
class TossRatingDisplay extends StatelessWidget {
  const TossRatingDisplay({
    super.key,
    required this.value,
    this.maxValue = 5,
    this.size = 16,
    this.showValue = true,
    this.reviewCount,
  });

  /// 현재 값
  final double value;

  /// 최대 값
  final int maxValue;

  /// 아이콘 크기
  final double size;

  /// 값 표시
  final bool showValue;

  /// 리뷰 수
  final int? reviewCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 별점 아이콘들
        ...List.generate(maxValue, (index) {
          final fillAmount = (value - index).clamp(0.0, 1.0);

          return Padding(
            padding: EdgeInsets.only(right: index < maxValue - 1 ? 2 : 0),
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(
                children: [
                  Icon(
                    Icons.star,
                    size: size,
                    color: colors.grey200,
                  ),
                  ClipRect(
                    clipper: _RatingClipper(fillAmount),
                    child: Icon(
                      Icons.star,
                      size: size,
                      color: colors.orange500,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),

        if (showValue) ...[
          const SizedBox(width: 4),
          Text(
            value.toStringAsFixed(1),
            style: TossTextStyle.caption(
              color: colors.grey700,
              weight: TossFontWeight.bold,
            ),
          ),
        ],

        if (reviewCount != null) ...[
          const SizedBox(width: 4),
          Text(
            '($reviewCount)',
            style: TossTextStyle.caption(
              color: colors.grey400,
            ),
          ),
        ],
      ],
    );
  }
}

/// 리뷰 요약 컴포넌트
class TossRatingSummary extends StatelessWidget {
  const TossRatingSummary({
    super.key,
    required this.averageRating,
    required this.totalReviews,
    required this.distribution,
  });

  /// 평균 평점
  final double averageRating;

  /// 총 리뷰 수
  final int totalReviews;

  /// 분포 (5점부터 1점까지)
  final List<int> distribution;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final maxCount = distribution.reduce((a, b) => a > b ? a : b);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 평균 평점
        Column(
          children: [
            Text(
              averageRating.toStringAsFixed(1),
              style: TossTextStyle.t1(
                color: colors.grey900,
                weight: TossFontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            TossRatingDisplay(
              value: averageRating,
              size: 20,
              showValue: false,
            ),
            const SizedBox(height: 4),
            Text(
              '$totalReviews개 리뷰',
              style: TossTextStyle.caption(color: colors.grey500),
            ),
          ],
        ),
        const SizedBox(width: TossSpacing.lg),

        // 분포 그래프
        Expanded(
          child: Column(
            children: List.generate(5, (index) {
              final star = 5 - index;
              final count = distribution[index];
              final percentage = maxCount > 0 ? count / maxCount : 0.0;

              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Text(
                      '$star',
                      style: TossTextStyle.caption(color: colors.grey500),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.star, size: 12, color: colors.grey400),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Stack(
                        children: [
                          Container(
                            height: 8,
                            decoration: BoxDecoration(
                              color: colors.grey100,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          FractionallySizedBox(
                            widthFactor: percentage,
                            child: Container(
                              height: 8,
                              decoration: BoxDecoration(
                                color: colors.orange500,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 32,
                      child: Text(
                        '$count',
                        style: TossTextStyle.caption(color: colors.grey500),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}
