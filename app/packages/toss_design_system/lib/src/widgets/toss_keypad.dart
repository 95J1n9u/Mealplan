import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import 'toss_spacing.dart';

/// 키패드 타입
enum TossKeypadType {
  /// 숫자 키패드
  number,

  /// 금액 키패드
  amount,

  /// PIN 키패드
  pin,

  /// 전화번호 키패드
  phone,
}

/// 토스 스타일 키패드
///
/// 숫자 입력을 위한 키패드 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossKeypad(
///   onKeyPressed: (key) => handleKey(key),
///   onDelete: () => deleteLastDigit(),
/// )
///
/// TossKeypad.amount(
///   value: amount,
///   onChanged: (value) => setState(() => amount = value),
///   maxValue: 10000000,
/// )
/// ```
class TossKeypad extends StatelessWidget {
  const TossKeypad({
    super.key,
    required this.onKeyPressed,
    this.onDelete,
    this.onClear,
    this.type = TossKeypadType.number,
    this.showDecimal = false,
    this.deleteIcon,
    this.leftButton,
    this.hapticFeedback = true,
    this.buttonHeight = 56,
    this.spacing = 8,
  });

  /// 금액 입력 키패드
  factory TossKeypad.amount({
    Key? key,
    required int value,
    required ValueChanged<int> onChanged,
    int maxValue = 999999999,
    bool hapticFeedback = true,
  }) {
    return _TossAmountKeypad(
      key: key,
      value: value,
      onChanged: onChanged,
      maxValue: maxValue,
      hapticFeedback: hapticFeedback,
    );
  }

  /// PIN 입력 키패드
  factory TossKeypad.pin({
    Key? key,
    required ValueChanged<String> onComplete,
    int pinLength = 6,
    bool shuffled = false,
    bool hapticFeedback = true,
  }) {
    return _TossPinKeypad(
      key: key,
      onComplete: onComplete,
      pinLength: pinLength,
      shuffled: shuffled,
      hapticFeedback: hapticFeedback,
    );
  }

  /// 키 누름 콜백
  final ValueChanged<String> onKeyPressed;

  /// 삭제 콜백
  final VoidCallback? onDelete;

  /// 전체 삭제 콜백
  final VoidCallback? onClear;

  /// 키패드 타입
  final TossKeypadType type;

  /// 소수점 표시
  final bool showDecimal;

  /// 삭제 아이콘
  final Widget? deleteIcon;

  /// 왼쪽 버튼
  final Widget? leftButton;

  /// 햅틱 피드백
  final bool hapticFeedback;

  /// 버튼 높이
  final double buttonHeight;

  /// 간격
  final double spacing;

  void _handleKeyPress(String key) {
    if (hapticFeedback) {
      HapticFeedback.lightImpact();
    }
    onKeyPressed(key);
  }

  void _handleDelete() {
    if (hapticFeedback) {
      HapticFeedback.lightImpact();
    }
    onDelete?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1, 2, 3
        Row(
          children: [
            _buildKeyButton(context, '1'),
            SizedBox(width: spacing),
            _buildKeyButton(context, '2'),
            SizedBox(width: spacing),
            _buildKeyButton(context, '3'),
          ],
        ),
        SizedBox(height: spacing),
        // 4, 5, 6
        Row(
          children: [
            _buildKeyButton(context, '4'),
            SizedBox(width: spacing),
            _buildKeyButton(context, '5'),
            SizedBox(width: spacing),
            _buildKeyButton(context, '6'),
          ],
        ),
        SizedBox(height: spacing),
        // 7, 8, 9
        Row(
          children: [
            _buildKeyButton(context, '7'),
            SizedBox(width: spacing),
            _buildKeyButton(context, '8'),
            SizedBox(width: spacing),
            _buildKeyButton(context, '9'),
          ],
        ),
        SizedBox(height: spacing),
        // 하단 행
        Row(
          children: [
            // 왼쪽 버튼
            Expanded(
              child: leftButton ??
                  (showDecimal
                      ? _buildKeyButton(context, '.')
                      : SizedBox(height: buttonHeight)),
            ),
            SizedBox(width: spacing),
            _buildKeyButton(context, '0'),
            SizedBox(width: spacing),
            // 삭제 버튼
            Expanded(
              child: _TossKeypadButton(
                height: buttonHeight,
                onTap: _handleDelete,
                onLongPress: onClear,
                child: deleteIcon ??
                    Icon(
                      Icons.backspace_outlined,
                      color: colors.grey600,
                      size: 24,
                    ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKeyButton(BuildContext context, String key) {
    final colors = context.tossColors;

    return Expanded(
      child: _TossKeypadButton(
        height: buttonHeight,
        onTap: () => _handleKeyPress(key),
        child: Text(
          key,
          style: TossTextStyle.t2(
            color: colors.grey900,
            weight: TossFontWeight.medium,
          ),
        ),
      ),
    );
  }
}

/// 키패드 버튼
class _TossKeypadButton extends StatefulWidget {
  const _TossKeypadButton({
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.height = 56,
  });

  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double height;

  @override
  State<_TossKeypadButton> createState() => _TossKeypadButtonState();
}

class _TossKeypadButtonState extends State<_TossKeypadButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedContainer(
        duration: TossDuration.fast,
        height: widget.height,
        decoration: BoxDecoration(
          color: _isPressed ? colors.grey100 : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: widget.child,
      ),
    );
  }
}

/// 금액 키패드
class _TossAmountKeypad extends TossKeypad {
  const _TossAmountKeypad({
    super.key,
    required this.value,
    required this.onChanged,
    this.maxValue = 999999999,
    super.hapticFeedback,
  }) : super(onKeyPressed: _emptyCallback);

  final int value;
  final ValueChanged<int> onChanged;
  final int maxValue;

  static void _emptyCallback(String key) {}

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    void handleKey(String key) {
      if (hapticFeedback) {
        HapticFeedback.lightImpact();
      }

      final currentStr = value.toString();
      final newStr = currentStr == '0' ? key : currentStr + key;
      final newValue = int.tryParse(newStr) ?? 0;

      if (newValue <= maxValue) {
        onChanged(newValue);
      }
    }

    void handleDelete() {
      if (hapticFeedback) {
        HapticFeedback.lightImpact();
      }

      final currentStr = value.toString();
      if (currentStr.length > 1) {
        onChanged(int.parse(currentStr.substring(0, currentStr.length - 1)));
      } else {
        onChanged(0);
      }
    }

    void handleClear() {
      if (hapticFeedback) {
        HapticFeedback.mediumImpact();
      }
      onChanged(0);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 빠른 금액 버튼
        Row(
          children: [
            _buildQuickButton(context, '+1만', () {
              final newValue = value + 10000;
              if (newValue <= maxValue) onChanged(newValue);
            }),
            const SizedBox(width: 8),
            _buildQuickButton(context, '+5만', () {
              final newValue = value + 50000;
              if (newValue <= maxValue) onChanged(newValue);
            }),
            const SizedBox(width: 8),
            _buildQuickButton(context, '+10만', () {
              final newValue = value + 100000;
              if (newValue <= maxValue) onChanged(newValue);
            }),
            const SizedBox(width: 8),
            _buildQuickButton(context, '전액', () {
              onChanged(maxValue);
            }),
          ],
        ),
        const SizedBox(height: TossSpacing.md),

        // 숫자 키패드
        Column(
          children: [
            Row(
              children: [
                _buildKey(context, '1', () => handleKey('1')),
                const SizedBox(width: 8),
                _buildKey(context, '2', () => handleKey('2')),
                const SizedBox(width: 8),
                _buildKey(context, '3', () => handleKey('3')),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _buildKey(context, '4', () => handleKey('4')),
                const SizedBox(width: 8),
                _buildKey(context, '5', () => handleKey('5')),
                const SizedBox(width: 8),
                _buildKey(context, '6', () => handleKey('6')),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _buildKey(context, '7', () => handleKey('7')),
                const SizedBox(width: 8),
                _buildKey(context, '8', () => handleKey('8')),
                const SizedBox(width: 8),
                _buildKey(context, '9', () => handleKey('9')),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _buildKey(context, '00', () {
                  handleKey('0');
                  handleKey('0');
                }),
                const SizedBox(width: 8),
                _buildKey(context, '0', () => handleKey('0')),
                const SizedBox(width: 8),
                Expanded(
                  child: _TossKeypadButton(
                    onTap: handleDelete,
                    onLongPress: handleClear,
                    child: Icon(
                      Icons.backspace_outlined,
                      color: colors.grey600,
                      size: 24,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuickButton(BuildContext context, String label, VoidCallback onTap) {
    final colors = context.tossColors;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (hapticFeedback) {
            HapticFeedback.lightImpact();
          }
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: colors.grey100,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TossTextStyle.caption(
              color: colors.grey700,
              weight: TossFontWeight.medium,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKey(BuildContext context, String key, VoidCallback onTap) {
    final colors = context.tossColors;

    return Expanded(
      child: _TossKeypadButton(
        onTap: onTap,
        child: Text(
          key,
          style: TossTextStyle.t2(
            color: colors.grey900,
            weight: TossFontWeight.medium,
          ),
        ),
      ),
    );
  }
}

/// PIN 키패드
class _TossPinKeypad extends TossKeypad {
  const _TossPinKeypad({
    super.key,
    required this.onComplete,
    this.pinLength = 6,
    this.shuffled = false,
    super.hapticFeedback,
  }) : super(onKeyPressed: _emptyCallback);

  final ValueChanged<String> onComplete;
  final int pinLength;
  final bool shuffled;

  static void _emptyCallback(String key) {}

  @override
  Widget build(BuildContext context) {
    return _TossPinKeypadContent(
      onComplete: onComplete,
      pinLength: pinLength,
      shuffled: shuffled,
      hapticFeedback: hapticFeedback,
    );
  }
}

class _TossPinKeypadContent extends StatefulWidget {
  const _TossPinKeypadContent({
    required this.onComplete,
    required this.pinLength,
    required this.shuffled,
    required this.hapticFeedback,
  });

  final ValueChanged<String> onComplete;
  final int pinLength;
  final bool shuffled;
  final bool hapticFeedback;

  @override
  State<_TossPinKeypadContent> createState() => _TossPinKeypadContentState();
}

class _TossPinKeypadContentState extends State<_TossPinKeypadContent> {
  String _pin = '';
  late List<String> _keys;

  @override
  void initState() {
    super.initState();
    _shuffleKeys();
  }

  void _shuffleKeys() {
    _keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];
    if (widget.shuffled) {
      _keys.shuffle();
    }
  }

  void _handleKey(String key) {
    if (widget.hapticFeedback) {
      HapticFeedback.lightImpact();
    }

    if (_pin.length < widget.pinLength) {
      setState(() {
        _pin += key;
      });

      if (_pin.length == widget.pinLength) {
        widget.onComplete(_pin);
      }
    }
  }

  void _handleDelete() {
    if (widget.hapticFeedback) {
      HapticFeedback.lightImpact();
    }

    if (_pin.isNotEmpty) {
      setState(() {
        _pin = _pin.substring(0, _pin.length - 1);
      });
    }
  }

  void _handleClear() {
    if (widget.hapticFeedback) {
      HapticFeedback.mediumImpact();
    }

    setState(() {
      _pin = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // PIN 표시
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.pinLength, (index) {
            final isFilled = index < _pin.length;

            return Container(
              width: 16,
              height: 16,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isFilled ? colors.primary : colors.grey200,
              ),
            );
          }),
        ),
        const SizedBox(height: TossSpacing.xl),

        // 키패드
        Column(
          children: [
            Row(
              children: [
                _buildKey(context, _keys[0]),
                const SizedBox(width: 8),
                _buildKey(context, _keys[1]),
                const SizedBox(width: 8),
                _buildKey(context, _keys[2]),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _buildKey(context, _keys[3]),
                const SizedBox(width: 8),
                _buildKey(context, _keys[4]),
                const SizedBox(width: 8),
                _buildKey(context, _keys[5]),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _buildKey(context, _keys[6]),
                const SizedBox(width: 8),
                _buildKey(context, _keys[7]),
                const SizedBox(width: 8),
                _buildKey(context, _keys[8]),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                // 전체 삭제
                Expanded(
                  child: _TossKeypadButton(
                    onTap: _handleClear,
                    child: Text(
                      '전체삭제',
                      style: TossTextStyle.caption(
                        color: colors.grey500,
                        weight: TossFontWeight.medium,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildKey(context, _keys[9]),
                const SizedBox(width: 8),
                // 삭제
                Expanded(
                  child: _TossKeypadButton(
                    onTap: _handleDelete,
                    child: Icon(
                      Icons.backspace_outlined,
                      color: colors.grey600,
                      size: 24,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKey(BuildContext context, String key) {
    final colors = context.tossColors;

    return Expanded(
      child: _TossKeypadButton(
        onTap: () => _handleKey(key),
        child: Text(
          key,
          style: TossTextStyle.t2(
            color: colors.grey900,
            weight: TossFontWeight.medium,
          ),
        ),
      ),
    );
  }
}

/// 금액 디스플레이
class TossAmountDisplay extends StatelessWidget {
  const TossAmountDisplay({
    super.key,
    required this.value,
    this.currency = '원',
    this.placeholder = '0',
    this.maxValue,
    this.showCursor = true,
  });

  /// 금액
  final int value;

  /// 통화 단위
  final String currency;

  /// 플레이스홀더
  final String placeholder;

  /// 최대 값
  final int? maxValue;

  /// 커서 표시
  final bool showCursor;

  String _formatNumber(int number) {
    return number.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final isZero = value == 0;
    final isMax = maxValue != null && value >= maxValue!;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          isZero ? placeholder : _formatNumber(value),
          style: TossTextStyle.t1(
            color: isZero ? colors.grey400 : colors.grey900,
            weight: TossFontWeight.bold,
          ).copyWith(fontSize: 36),
        ),
        if (showCursor && !isZero)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 500),
            builder: (context, value, child) {
              return Opacity(
                opacity: value > 0.5 ? 1 : 0,
                child: Container(
                  width: 2,
                  height: 36,
                  margin: const EdgeInsets.only(left: 2),
                  color: colors.primary,
                ),
              );
            },
          ),
        const SizedBox(width: 4),
        Text(
          currency,
          style: TossTextStyle.t2(
            color: isZero ? colors.grey400 : colors.grey900,
            weight: TossFontWeight.bold,
          ),
        ),
        if (isMax) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '최대',
              style: TossTextStyle.caption(
                color: colors.primary,
                weight: TossFontWeight.bold,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
