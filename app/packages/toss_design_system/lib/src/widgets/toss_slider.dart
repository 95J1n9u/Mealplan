import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import 'toss_spacing.dart';

/// 슬라이더 스타일
enum TossSliderStyle {
  /// 기본
  standard,

  /// 컬러풀
  colorful,

  /// 미니멀
  minimal,
}

/// 토스 스타일 슬라이더
///
/// 값 범위를 선택할 수 있는 슬라이더 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossSlider(
///   value: _value,
///   min: 0,
///   max: 100,
///   onChanged: (value) => setState(() => _value = value),
/// )
///
/// TossSlider.labeled(
///   value: _value,
///   min: 0,
///   max: 1000000,
///   label: '투자 금액',
///   formatValue: (v) => '${v.toInt().toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}원',
///   onChanged: (value) => setState(() => _value = value),
/// )
/// ```
class TossSlider extends StatefulWidget {
  const TossSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.style = TossSliderStyle.standard,
    this.label,
    this.showValue = false,
    this.formatValue,
    this.enabled = true,
    this.activeColor,
    this.inactiveColor,
    this.thumbColor,
  });

  /// 레이블이 있는 슬라이더
  factory TossSlider.labeled({
    Key? key,
    required double value,
    required ValueChanged<double> onChanged,
    double min = 0.0,
    double max = 1.0,
    int? divisions,
    required String label,
    String Function(double)? formatValue,
    bool enabled = true,
  }) {
    return TossSlider(
      key: key,
      value: value,
      onChanged: onChanged,
      min: min,
      max: max,
      divisions: divisions,
      label: label,
      showValue: true,
      formatValue: formatValue,
      enabled: enabled,
    );
  }

  /// 범위 선택 슬라이더
  static Widget range({
    Key? key,
    required double start,
    required double end,
    required ValueChanged<RangeValues> onChanged,
    double min = 0.0,
    double max = 1.0,
    int? divisions,
    String? label,
    String Function(double)? formatValue,
    bool enabled = true,
  }) {
    return TossRangeSlider(
      key: key,
      start: start,
      end: end,
      onChanged: onChanged,
      min: min,
      max: max,
      divisions: divisions,
      label: label,
      formatValue: formatValue,
      enabled: enabled,
    );
  }

  /// 현재 값
  final double value;

  /// 값 변경 콜백
  final ValueChanged<double> onChanged;

  /// 최소값
  final double min;

  /// 최대값
  final double max;

  /// 분할 수
  final int? divisions;

  /// 스타일
  final TossSliderStyle style;

  /// 레이블
  final String? label;

  /// 값 표시 여부
  final bool showValue;

  /// 값 포맷 함수
  final String Function(double)? formatValue;

  /// 활성화 여부
  final bool enabled;

  /// 활성 색상
  final Color? activeColor;

  /// 비활성 색상
  final Color? inactiveColor;

  /// 썸 색상
  final Color? thumbColor;

  @override
  State<TossSlider> createState() => _TossSliderState();
}

class _TossSliderState extends State<TossSlider> {
  bool _isDragging = false;

  String _formatValue(double value) {
    if (widget.formatValue != null) {
      return widget.formatValue!(value);
    }
    if (widget.divisions != null) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    final activeColor = widget.activeColor ?? colors.primary;
    final inactiveColor = widget.inactiveColor ?? colors.grey200;
    final thumbColor = widget.thumbColor ?? Colors.white;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 레이블과 값
        if (widget.label != null || widget.showValue) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (widget.label != null)
                Text(
                  widget.label!,
                  style: TossTextStyle.body(
                    color: widget.enabled ? colors.grey700 : colors.grey400,
                    weight: TossFontWeight.medium,
                  ),
                ),
              if (widget.showValue)
                AnimatedDefaultTextStyle(
                  duration: TossDuration.fast,
                  style: TossTextStyle.body(
                    color: _isDragging ? colors.primary : colors.grey900,
                    weight: _isDragging
                        ? TossFontWeight.bold
                        : TossFontWeight.medium,
                  ),
                  child: Text(_formatValue(widget.value)),
                ),
            ],
          ),
          const SizedBox(height: TossSpacing.sm),
        ],

        // 슬라이더
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: widget.enabled ? activeColor : colors.grey300,
            inactiveTrackColor: inactiveColor,
            thumbColor: thumbColor,
            overlayColor: activeColor.withValues(alpha: 0.1),
            trackHeight: widget.style == TossSliderStyle.minimal ? 2 : 4,
            thumbShape: _buildThumbShape(),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
            trackShape: const RoundedRectSliderTrackShape(),
          ),
          child: Slider(
            value: widget.value,
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            onChanged: widget.enabled
                ? (value) {
                    widget.onChanged(value);
                  }
                : null,
            onChangeStart: (_) {
              setState(() => _isDragging = true);
            },
            onChangeEnd: (_) {
              setState(() => _isDragging = false);
            },
          ),
        ),

        // 최소/최대 값 레이블
        if (widget.showValue) ...[
          const SizedBox(height: TossSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatValue(widget.min),
                style: TossTextStyle.caption(color: colors.grey400),
              ),
              Text(
                _formatValue(widget.max),
                style: TossTextStyle.caption(color: colors.grey400),
              ),
            ],
          ),
        ],
      ],
    );
  }

  SliderComponentShape _buildThumbShape() {
    switch (widget.style) {
      case TossSliderStyle.minimal:
        return const RoundSliderThumbShape(enabledThumbRadius: 6);
      case TossSliderStyle.colorful:
        return const RoundSliderThumbShape(enabledThumbRadius: 12);
      default:
        return const RoundSliderThumbShape(enabledThumbRadius: 10);
    }
  }
}

/// 토스 스타일 범위 슬라이더
class TossRangeSlider extends StatefulWidget {
  const TossRangeSlider({
    super.key,
    required this.start,
    required this.end,
    required this.onChanged,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.label,
    this.formatValue,
    this.enabled = true,
  });

  /// 시작 값
  final double start;

  /// 종료 값
  final double end;

  /// 값 변경 콜백
  final ValueChanged<RangeValues> onChanged;

  /// 최소값
  final double min;

  /// 최대값
  final double max;

  /// 분할 수
  final int? divisions;

  /// 레이블
  final String? label;

  /// 값 포맷 함수
  final String Function(double)? formatValue;

  /// 활성화 여부
  final bool enabled;

  @override
  State<TossRangeSlider> createState() => _TossRangeSliderState();
}

class _TossRangeSliderState extends State<TossRangeSlider> {
  String _formatValue(double value) {
    if (widget.formatValue != null) {
      return widget.formatValue!(value);
    }
    return value.toInt().toString();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 레이블
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: TossTextStyle.body(
              color: widget.enabled ? colors.grey700 : colors.grey400,
              weight: TossFontWeight.medium,
            ),
          ),
          const SizedBox(height: TossSpacing.sm),
        ],

        // 범위 슬라이더
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: widget.enabled ? colors.primary : colors.grey300,
            inactiveTrackColor: colors.grey200,
            thumbColor: Colors.white,
            overlayColor: colors.primary.withValues(alpha: 0.1),
            trackHeight: 4,
            rangeThumbShape: const RoundRangeSliderThumbShape(
              enabledThumbRadius: 10,
            ),
          ),
          child: RangeSlider(
            values: RangeValues(widget.start, widget.end),
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            onChanged: widget.enabled ? widget.onChanged : null,
          ),
        ),

        // 선택된 범위 표시
        const SizedBox(height: TossSpacing.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${_formatValue(widget.start)} ~ ${_formatValue(widget.end)}',
              style: TossTextStyle.body(
                color: colors.primary,
                weight: TossFontWeight.medium,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 스텝 슬라이더 (단계별 선택)
class TossStepSlider extends StatelessWidget {
  const TossStepSlider({
    super.key,
    required this.value,
    required this.steps,
    required this.onChanged,
    this.label,
    this.enabled = true,
  });

  /// 현재 선택된 인덱스
  final int value;

  /// 단계 목록
  final List<String> steps;

  /// 값 변경 콜백
  final ValueChanged<int> onChanged;

  /// 레이블
  final String? label;

  /// 활성화 여부
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 레이블
        if (label != null) ...[
          Text(
            label!,
            style: TossTextStyle.body(
              color: enabled ? colors.grey700 : colors.grey400,
              weight: TossFontWeight.medium,
            ),
          ),
          const SizedBox(height: TossSpacing.md),
        ],

        // 스텝 인디케이터
        Row(
          children: List.generate(steps.length, (index) {
            final isSelected = index == value;
            final isPassed = index < value;

            return Expanded(
              child: GestureDetector(
                onTap: enabled ? () => onChanged(index) : null,
                child: Column(
                  children: [
                    // 라인
                    Row(
                      children: [
                        if (index > 0)
                          Expanded(
                            child: Container(
                              height: 2,
                              color: isPassed || isSelected
                                  ? colors.primary
                                  : colors.grey200,
                            ),
                          ),
                        // 점
                        Container(
                          width: isSelected ? 16 : 12,
                          height: isSelected ? 16 : 12,
                          decoration: BoxDecoration(
                            color: isPassed || isSelected
                                ? colors.primary
                                : colors.grey200,
                            shape: BoxShape.circle,
                            border: isSelected
                                ? Border.all(color: colors.primary, width: 3)
                                : null,
                          ),
                          child: isSelected
                              ? Center(
                                  child: Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        if (index < steps.length - 1)
                          Expanded(
                            child: Container(
                              height: 2,
                              color: isPassed
                                  ? colors.primary
                                  : colors.grey200,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: TossSpacing.sm),
                    // 레이블
                    Text(
                      steps[index],
                      style: TossTextStyle.caption(
                        color: isSelected
                            ? colors.primary
                            : isPassed
                                ? colors.grey700
                                : colors.grey400,
                        weight: isSelected
                            ? TossFontWeight.bold
                            : TossFontWeight.regular,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
