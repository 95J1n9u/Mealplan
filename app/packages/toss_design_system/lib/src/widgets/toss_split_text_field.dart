import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../colors/toss_adaptive_colors.dart';
import '../animations/toss_duration.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 분할 텍스트 필드 스타일
enum TossSplitTextFieldStyle {
  /// 박스
  box,

  /// 언더라인
  underline,

  /// 원형
  circle,
}

/// 토스 스타일 분할 텍스트 필드
///
/// OTP, 인증번호, PIN 입력에 사용되는 분할된 입력 필드입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossSplitTextField(
///   length: 6,
///   onCompleted: (code) => verifyCode(code),
/// )
///
/// TossSplitTextField.pin(
///   length: 4,
///   obscure: true,
///   onCompleted: (pin) => verifyPin(pin),
/// )
/// ```
class TossSplitTextField extends StatefulWidget {
  const TossSplitTextField({
    super.key,
    required this.length,
    this.controller,
    this.style = TossSplitTextFieldStyle.box,
    this.obscure = false,
    this.obscureCharacter = '●',
    this.autofocus = true,
    this.enabled = true,
    this.keyboardType = TextInputType.number,
    this.inputFormatters,
    this.boxWidth = 48,
    this.boxHeight = 56,
    this.spacing = 8,
    this.errorText,
    this.onChanged,
    this.onCompleted,
    this.focusNode,
  });

  /// PIN 입력용
  factory TossSplitTextField.pin({
    Key? key,
    int length = 4,
    TextEditingController? controller,
    TossSplitTextFieldStyle style = TossSplitTextFieldStyle.circle,
    bool obscure = true,
    bool autofocus = true,
    bool enabled = true,
    String? errorText,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onCompleted,
    FocusNode? focusNode,
  }) {
    return TossSplitTextField(
      key: key,
      length: length,
      controller: controller,
      style: style,
      obscure: obscure,
      autofocus: autofocus,
      enabled: enabled,
      boxWidth: 16,
      boxHeight: 16,
      spacing: 16,
      errorText: errorText,
      onChanged: onChanged,
      onCompleted: onCompleted,
      focusNode: focusNode,
    );
  }

  /// OTP 입력용
  factory TossSplitTextField.otp({
    Key? key,
    int length = 6,
    TextEditingController? controller,
    TossSplitTextFieldStyle style = TossSplitTextFieldStyle.box,
    bool autofocus = true,
    bool enabled = true,
    String? errorText,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onCompleted,
    FocusNode? focusNode,
  }) {
    return TossSplitTextField(
      key: key,
      length: length,
      controller: controller,
      style: style,
      obscure: false,
      autofocus: autofocus,
      enabled: enabled,
      boxWidth: 44,
      boxHeight: 52,
      spacing: 8,
      errorText: errorText,
      onChanged: onChanged,
      onCompleted: onCompleted,
      focusNode: focusNode,
    );
  }

  /// 입력 길이
  final int length;

  /// 컨트롤러
  final TextEditingController? controller;

  /// 스타일
  final TossSplitTextFieldStyle style;

  /// 마스킹 여부
  final bool obscure;

  /// 마스킹 문자
  final String obscureCharacter;

  /// 자동 포커스
  final bool autofocus;

  /// 활성화 여부
  final bool enabled;

  /// 키보드 타입
  final TextInputType keyboardType;

  /// 입력 포맷터
  final List<TextInputFormatter>? inputFormatters;

  /// 박스 너비
  final double boxWidth;

  /// 박스 높이
  final double boxHeight;

  /// 박스 간격
  final double spacing;

  /// 에러 텍스트
  final String? errorText;

  /// 변경 콜백
  final ValueChanged<String>? onChanged;

  /// 완료 콜백
  final ValueChanged<String>? onCompleted;

  /// 포커스 노드
  final FocusNode? focusNode;

  @override
  State<TossSplitTextField> createState() => _TossSplitTextFieldState();
}

class _TossSplitTextFieldState extends State<TossSplitTextField>
    with SingleTickerProviderStateMixin {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  late AnimationController _cursorController;
  String _value = '';

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController();
    _focusNode = widget.focusNode ?? FocusNode();
    _controller.addListener(_onTextChange);

    _cursorController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    if (widget.focusNode == null) {
      _focusNode.dispose();
    }
    _cursorController.dispose();
    super.dispose();
  }

  void _onTextChange() {
    final text = _controller.text;
    if (text.length <= widget.length) {
      setState(() {
        _value = text;
      });
      widget.onChanged?.call(text);
      if (text.length == widget.length) {
        widget.onCompleted?.call(text);
      }
    } else {
      _controller.text = text.substring(0, widget.length);
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: widget.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final hasError = widget.errorText != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            _focusNode.requestFocus();
          },
          child: Stack(
            children: [
              // 숨겨진 텍스트 필드
              Opacity(
                opacity: 0,
                child: SizedBox(
                  height: 1,
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    autofocus: widget.autofocus,
                    enabled: widget.enabled,
                    keyboardType: widget.keyboardType,
                    inputFormatters: widget.inputFormatters ??
                        [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(widget.length),
                        ],
                  ),
                ),
              ),

              // 분할된 박스들
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(widget.length, (index) {
                  final isFilled = index < _value.length;
                  final isCurrent = index == _value.length && _focusNode.hasFocus;
                  final char = isFilled ? _value[index] : '';

                  return Padding(
                    padding: EdgeInsets.only(
                      right: index < widget.length - 1 ? widget.spacing : 0,
                    ),
                    child: _buildBox(
                      colors,
                      char,
                      isFilled,
                      isCurrent,
                      hasError,
                    ),
                  );
                }),
              ),
            ],
          ),
        ),

        // 에러 텍스트
        if (hasError) ...[
          const SizedBox(height: TossSpacing.sm),
          Text(
            widget.errorText!,
            style: TossTextStyle.caption(color: colors.red500),
          ),
        ],
      ],
    );
  }

  Widget _buildBox(
    TossAdaptiveColors colors,
    String char,
    bool isFilled,
    bool isCurrent,
    bool hasError,
  ) {
    final displayChar = widget.obscure && isFilled
        ? widget.obscureCharacter
        : char;

    switch (widget.style) {
      case TossSplitTextFieldStyle.underline:
        return _buildUnderlineBox(
          colors, displayChar, isFilled, isCurrent, hasError,
        );

      case TossSplitTextFieldStyle.circle:
        return _buildCircleBox(
          colors, isFilled, isCurrent, hasError,
        );

      default:
        return _buildDefaultBox(
          colors, displayChar, isFilled, isCurrent, hasError,
        );
    }
  }

  Widget _buildDefaultBox(
    TossAdaptiveColors colors,
    String char,
    bool isFilled,
    bool isCurrent,
    bool hasError,
  ) {
    return AnimatedContainer(
      duration: TossDuration.fast,
      width: widget.boxWidth,
      height: widget.boxHeight,
      decoration: BoxDecoration(
        color: isFilled ? colors.grey50 : colors.grey100,
        borderRadius: TossRadius.borderMd,
        border: Border.all(
          color: hasError
              ? colors.red500
              : isCurrent
                  ? colors.primary
                  : isFilled
                      ? colors.grey300
                      : Colors.transparent,
          width: isCurrent ? 2 : 1,
        ),
      ),
      alignment: Alignment.center,
      child: isCurrent && !isFilled
          ? AnimatedBuilder(
              animation: _cursorController,
              builder: (context, child) {
                return Opacity(
                  opacity: _cursorController.value,
                  child: Container(
                    width: 2,
                    height: 24,
                    color: colors.primary,
                  ),
                );
              },
            )
          : Text(
              char,
              style: TossTextStyle.t3(
                color: colors.grey900,
                weight: TossFontWeight.semiBold,
              ),
            ),
    );
  }

  Widget _buildUnderlineBox(
    TossAdaptiveColors colors,
    String char,
    bool isFilled,
    bool isCurrent,
    bool hasError,
  ) {
    return AnimatedContainer(
      duration: TossDuration.fast,
      width: widget.boxWidth,
      height: widget.boxHeight,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: hasError
                ? colors.red500
                : isCurrent
                    ? colors.primary
                    : isFilled
                        ? colors.grey700
                        : colors.grey300,
            width: isCurrent ? 2 : 1,
          ),
        ),
      ),
      alignment: Alignment.center,
      child: isCurrent && !isFilled
          ? AnimatedBuilder(
              animation: _cursorController,
              builder: (context, child) {
                return Opacity(
                  opacity: _cursorController.value,
                  child: Container(
                    width: 2,
                    height: 24,
                    color: colors.primary,
                  ),
                );
              },
            )
          : Text(
              char,
              style: TossTextStyle.t3(
                color: colors.grey900,
                weight: TossFontWeight.semiBold,
              ),
            ),
    );
  }

  Widget _buildCircleBox(
    TossAdaptiveColors colors,
    bool isFilled,
    bool isCurrent,
    bool hasError,
  ) {
    return AnimatedContainer(
      duration: TossDuration.fast,
      width: widget.boxWidth,
      height: widget.boxHeight,
      decoration: BoxDecoration(
        color: isFilled
            ? (hasError ? colors.red500 : colors.grey900)
            : colors.grey300,
        shape: BoxShape.circle,
        border: isCurrent
            ? Border.all(
                color: colors.primary,
                width: 2,
              )
            : null,
      ),
    );
  }
}

/// 분할 텍스트 필드 그룹 (하이픈 구분)
///
/// 전화번호, 주민등록번호 등 하이픈으로 구분된 입력 필드입니다.
class TossSplitTextFieldGroup extends StatelessWidget {
  const TossSplitTextFieldGroup({
    super.key,
    required this.segments,
    this.controllers,
    this.separator = '-',
    this.autofocus = true,
    this.onCompleted,
    this.errorText,
  });

  /// 세그먼트별 길이 [3, 4, 4] -> XXX-XXXX-XXXX
  final List<int> segments;

  /// 각 세그먼트의 컨트롤러
  final List<TextEditingController>? controllers;

  /// 구분자
  final String separator;

  /// 자동 포커스
  final bool autofocus;

  /// 완료 콜백 (전체 값)
  final ValueChanged<String>? onCompleted;

  /// 에러 텍스트
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final focusNodes = List.generate(segments.length, (_) => FocusNode());
    final textControllers = controllers ??
        List.generate(segments.length, (_) => TextEditingController());

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(segments.length * 2 - 1, (index) {
            if (index.isOdd) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: TossSpacing.sm),
                child: Text(
                  separator,
                  style: TossTextStyle.t4(color: colors.grey400),
                ),
              );
            }

            final segmentIndex = index ~/ 2;
            final length = segments[segmentIndex];

            return SizedBox(
              width: length * 20.0 + 24,
              child: TextField(
                controller: textControllers[segmentIndex],
                focusNode: focusNodes[segmentIndex],
                autofocus: autofocus && segmentIndex == 0,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: length,
                style: TossTextStyle.t5(
                  color: colors.grey900,
                  weight: TossFontWeight.semiBold,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: TossSpacing.smMd,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: TossRadius.borderMd,
                    borderSide: BorderSide(color: colors.grey200),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: TossRadius.borderMd,
                    borderSide: BorderSide(color: colors.primary, width: 2),
                  ),
                  errorBorder: OutlineInputBorder(
                    borderRadius: TossRadius.borderMd,
                    borderSide: BorderSide(color: colors.red500),
                  ),
                  filled: true,
                  fillColor: colors.grey50,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                ],
                onChanged: (value) {
                  if (value.length == length &&
                      segmentIndex < segments.length - 1) {
                    focusNodes[segmentIndex + 1].requestFocus();
                  }

                  // 완료 체크
                  bool allComplete = true;
                  String fullValue = '';
                  for (int i = 0; i < segments.length; i++) {
                    final text = textControllers[i].text;
                    if (text.length != segments[i]) {
                      allComplete = false;
                    }
                    fullValue += text;
                    if (i < segments.length - 1) {
                      fullValue += separator;
                    }
                  }
                  if (allComplete) {
                    onCompleted?.call(fullValue);
                  }
                },
              ),
            );
          }),
        ),

        // 에러 텍스트
        if (errorText != null) ...[
          const SizedBox(height: TossSpacing.sm),
          Text(
            errorText!,
            style: TossTextStyle.caption(color: colors.red500),
          ),
        ],
      ],
    );
  }
}
