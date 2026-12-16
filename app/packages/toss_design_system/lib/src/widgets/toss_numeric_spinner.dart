import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 숫자 스피너 스타일
enum TossNumericSpinnerStyle {
  /// 기본 (버튼이 양쪽)
  standard,

  /// 컴팩트 (버튼이 세로로)
  compact,

  /// 인라인 (버튼이 오른쪽)
  inline,
}

/// 토스 스타일 숫자 스피너
///
/// 숫자 값을 증감시킬 수 있는 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossNumericSpinner(
///   value: _quantity,
///   min: 1,
///   max: 99,
///   onChanged: (value) => setState(() => _quantity = value),
/// )
///
/// TossNumericSpinner.compact(
///   value: _count,
///   onChanged: (value) => setState(() => _count = value),
/// )
/// ```
class TossNumericSpinner extends StatefulWidget {
  const TossNumericSpinner({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 99,
    this.step = 1,
    this.style = TossNumericSpinnerStyle.standard,
    this.label,
    this.suffix,
    this.enabled = true,
    this.showInput = false,
    this.size = 40,
  });

  /// 컴팩트 스타일
  factory TossNumericSpinner.compact({
    Key? key,
    required int value,
    required ValueChanged<int> onChanged,
    int min = 0,
    int max = 99,
    int step = 1,
    String? label,
    bool enabled = true,
  }) {
    return TossNumericSpinner(
      key: key,
      value: value,
      onChanged: onChanged,
      min: min,
      max: max,
      step: step,
      style: TossNumericSpinnerStyle.compact,
      label: label,
      enabled: enabled,
      size: 32,
    );
  }

  /// 인라인 스타일
  factory TossNumericSpinner.inline({
    Key? key,
    required int value,
    required ValueChanged<int> onChanged,
    int min = 0,
    int max = 99,
    int step = 1,
    String? suffix,
    bool enabled = true,
  }) {
    return TossNumericSpinner(
      key: key,
      value: value,
      onChanged: onChanged,
      min: min,
      max: max,
      step: step,
      style: TossNumericSpinnerStyle.inline,
      suffix: suffix,
      enabled: enabled,
      size: 28,
    );
  }

  /// 수량 선택용
  factory TossNumericSpinner.quantity({
    Key? key,
    required int value,
    required ValueChanged<int> onChanged,
    int min = 1,
    int max = 99,
    bool enabled = true,
  }) {
    return TossNumericSpinner(
      key: key,
      value: value,
      onChanged: onChanged,
      min: min,
      max: max,
      step: 1,
      style: TossNumericSpinnerStyle.standard,
      enabled: enabled,
    );
  }

  /// 현재 값
  final int value;

  /// 값 변경 콜백
  final ValueChanged<int> onChanged;

  /// 최소값
  final int min;

  /// 최대값
  final int max;

  /// 증감 단위
  final int step;

  /// 스타일
  final TossNumericSpinnerStyle style;

  /// 레이블
  final String? label;

  /// 접미사
  final String? suffix;

  /// 활성화 여부
  final bool enabled;

  /// 입력 필드 표시 여부
  final bool showInput;

  /// 버튼 크기
  final double size;

  @override
  State<TossNumericSpinner> createState() => _TossNumericSpinnerState();
}

class _TossNumericSpinnerState extends State<TossNumericSpinner> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value.toString());
  }

  @override
  void didUpdateWidget(TossNumericSpinner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _controller.text = widget.value.toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _increment() {
    if (!widget.enabled) return;
    final newValue = widget.value + widget.step;
    if (newValue <= widget.max) {
      widget.onChanged(newValue);
      HapticFeedback.lightImpact();
    }
  }

  void _decrement() {
    if (!widget.enabled) return;
    final newValue = widget.value - widget.step;
    if (newValue >= widget.min) {
      widget.onChanged(newValue);
      HapticFeedback.lightImpact();
    }
  }

  void _onInputChanged(String text) {
    final value = int.tryParse(text);
    if (value != null && value >= widget.min && value <= widget.max) {
      widget.onChanged(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (widget.style) {
      case TossNumericSpinnerStyle.compact:
        return _buildCompactSpinner(context);
      case TossNumericSpinnerStyle.inline:
        return _buildInlineSpinner(context);
      default:
        return _buildStandardSpinner(context);
    }
  }

  Widget _buildStandardSpinner(BuildContext context) {
    final colors = context.tossColors;
    final canDecrement = widget.value > widget.min;
    final canIncrement = widget.value < widget.max;

    return Row(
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
          const SizedBox(width: TossSpacing.md),
        ],

        // 감소 버튼
        _SpinnerButton(
          icon: Icons.remove,
          onTap: _decrement,
          enabled: widget.enabled && canDecrement,
          size: widget.size,
        ),

        // 값 표시
        AnimatedContainer(
          duration: TossDuration.fast,
          curve: TossCurves.ease,
          constraints: BoxConstraints(minWidth: widget.size * 1.5),
          padding: const EdgeInsets.symmetric(horizontal: TossSpacing.sm),
          child: widget.showInput
              ? SizedBox(
                  width: 48,
                  child: TextField(
                    controller: _controller,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    enabled: widget.enabled,
                    style: TossTextStyle.t5(
                      color: widget.enabled ? colors.grey900 : colors.grey400,
                      weight: TossFontWeight.bold,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    onChanged: _onInputChanged,
                  ),
                )
              : Text(
                  widget.value.toString(),
                  textAlign: TextAlign.center,
                  style: TossTextStyle.t5(
                    color: widget.enabled ? colors.grey900 : colors.grey400,
                    weight: TossFontWeight.bold,
                  ),
                ),
        ),

        // 증가 버튼
        _SpinnerButton(
          icon: Icons.add,
          onTap: _increment,
          enabled: widget.enabled && canIncrement,
          size: widget.size,
        ),

        // 접미사
        if (widget.suffix != null) ...[
          const SizedBox(width: TossSpacing.xs),
          Text(
            widget.suffix!,
            style: TossTextStyle.body(
              color: colors.grey500,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCompactSpinner(BuildContext context) {
    final colors = context.tossColors;
    final canDecrement = widget.value > widget.min;
    final canIncrement = widget.value < widget.max;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: TossTextStyle.body(
              color: widget.enabled ? colors.grey700 : colors.grey400,
            ),
          ),
          const SizedBox(width: TossSpacing.md),
        ],
        Container(
          decoration: BoxDecoration(
            color: colors.grey100,
            borderRadius: TossRadius.borderMd,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SpinnerButton(
                icon: Icons.remove,
                onTap: _decrement,
                enabled: widget.enabled && canDecrement,
                size: widget.size,
                compact: true,
              ),
              Container(
                constraints: const BoxConstraints(minWidth: 32),
                padding: const EdgeInsets.symmetric(horizontal: TossSpacing.xs),
                child: Text(
                  widget.value.toString(),
                  textAlign: TextAlign.center,
                  style: TossTextStyle.body(
                    color: widget.enabled ? colors.grey900 : colors.grey400,
                    weight: TossFontWeight.bold,
                  ),
                ),
              ),
              _SpinnerButton(
                icon: Icons.add,
                onTap: _increment,
                enabled: widget.enabled && canIncrement,
                size: widget.size,
                compact: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInlineSpinner(BuildContext context) {
    final colors = context.tossColors;
    final canDecrement = widget.value > widget.min;
    final canIncrement = widget.value < widget.max;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.value.toString(),
          style: TossTextStyle.t5(
            color: widget.enabled ? colors.grey900 : colors.grey400,
            weight: TossFontWeight.bold,
          ),
        ),
        if (widget.suffix != null) ...[
          const SizedBox(width: 2),
          Text(
            widget.suffix!,
            style: TossTextStyle.body(color: colors.grey500),
          ),
        ],
        const SizedBox(width: TossSpacing.sm),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _InlineSpinnerButton(
              icon: Icons.keyboard_arrow_up,
              onTap: _increment,
              enabled: widget.enabled && canIncrement,
            ),
            _InlineSpinnerButton(
              icon: Icons.keyboard_arrow_down,
              onTap: _decrement,
              enabled: widget.enabled && canDecrement,
            ),
          ],
        ),
      ],
    );
  }
}

/// 스피너 버튼
class _SpinnerButton extends StatelessWidget {
  const _SpinnerButton({
    required this.icon,
    required this.onTap,
    required this.enabled,
    required this.size,
    this.compact = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;
  final double size;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: TossDuration.fast,
        width: size,
        height: size,
        decoration: compact
            ? null
            : BoxDecoration(
                color: enabled ? colors.grey100 : colors.grey50,
                shape: BoxShape.circle,
              ),
        child: Center(
          child: Icon(
            icon,
            size: size * 0.5,
            color: enabled ? colors.grey700 : colors.grey300,
          ),
        ),
      ),
    );
  }
}

/// 인라인 스피너 버튼
class _InlineSpinnerButton extends StatelessWidget {
  const _InlineSpinnerButton({
    required this.icon,
    required this.onTap,
    required this.enabled,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Icon(
        icon,
        size: 18,
        color: enabled ? colors.grey700 : colors.grey300,
      ),
    );
  }
}

/// 금액 입력 스피너
class TossAmountSpinner extends StatelessWidget {
  const TossAmountSpinner({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 10000000,
    this.presets = const [10000, 50000, 100000],
    this.enabled = true,
  });

  /// 현재 금액
  final int value;

  /// 값 변경 콜백
  final ValueChanged<int> onChanged;

  /// 최소값
  final int min;

  /// 최대값
  final int max;

  /// 프리셋 금액
  final List<int> presets;

  /// 활성화 여부
  final bool enabled;

  String _formatAmount(int amount) {
    return amount.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
        );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      children: [
        // 금액 표시
        Text(
          '${_formatAmount(value)}원',
          style: TossTextStyle.t2(
            color: enabled ? colors.grey900 : colors.grey400,
            weight: TossFontWeight.bold,
          ),
        ),
        const SizedBox(height: TossSpacing.md),

        // 프리셋 버튼들
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: presets.map((preset) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: TossSpacing.xs),
              child: _AmountPresetButton(
                amount: preset,
                onTap: enabled
                    ? () {
                        final newValue = value + preset;
                        if (newValue <= max) {
                          onChanged(newValue);
                        }
                      }
                    : null,
                enabled: enabled,
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: TossSpacing.sm),

        // 초기화 버튼
        TextButton(
          onPressed: enabled && value > min ? () => onChanged(min) : null,
          child: Text(
            '초기화',
            style: TossTextStyle.caption(
              color: enabled && value > min ? colors.grey500 : colors.grey300,
            ),
          ),
        ),
      ],
    );
  }
}

/// 금액 프리셋 버튼
class _AmountPresetButton extends StatelessWidget {
  const _AmountPresetButton({
    required this.amount,
    required this.onTap,
    required this.enabled,
  });

  final int amount;
  final VoidCallback? onTap;
  final bool enabled;

  String _formatAmount(int amount) {
    if (amount >= 10000) {
      return '+${amount ~/ 10000}만';
    }
    return '+${amount.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
        )}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: TossSpacing.md,
          vertical: TossSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: enabled ? colors.grey100 : colors.grey50,
          borderRadius: TossRadius.borderMd,
        ),
        child: Text(
          _formatAmount(amount),
          style: TossTextStyle.body(
            color: enabled ? colors.grey700 : colors.grey400,
            weight: TossFontWeight.medium,
          ),
        ),
      ),
    );
  }
}
