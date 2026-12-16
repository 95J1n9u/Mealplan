import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 토스 스타일 텍스트 영역
///
/// 멀티라인 텍스트 입력을 위한 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossTextArea(
///   controller: _controller,
///   hintText: '내용을 입력하세요',
///   maxLength: 500,
/// )
///
/// TossTextArea.resizable(
///   controller: _controller,
///   minLines: 3,
///   maxLines: 10,
/// )
/// ```
class TossTextArea extends StatefulWidget {
  const TossTextArea({
    super.key,
    this.controller,
    this.initialValue,
    this.hintText,
    this.labelText,
    this.helperText,
    this.errorText,
    this.minLines = 3,
    this.maxLines = 5,
    this.maxLength,
    this.showCounter = true,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.textInputAction,
    this.keyboardType = TextInputType.multiline,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.padding,
    this.backgroundColor,
    this.borderRadius,
  });

  /// 자동 크기 조절 텍스트 영역
  factory TossTextArea.resizable({
    Key? key,
    TextEditingController? controller,
    String? initialValue,
    String? hintText,
    String? labelText,
    String? helperText,
    String? errorText,
    int minLines = 3,
    int? maxLines,
    int? maxLength,
    bool showCounter = true,
    bool enabled = true,
    bool readOnly = false,
    bool autofocus = false,
    ValueChanged<String>? onChanged,
    FocusNode? focusNode,
  }) {
    return TossTextArea(
      key: key,
      controller: controller,
      initialValue: initialValue,
      hintText: hintText,
      labelText: labelText,
      helperText: helperText,
      errorText: errorText,
      minLines: minLines,
      maxLines: maxLines,
      maxLength: maxLength,
      showCounter: showCounter,
      enabled: enabled,
      readOnly: readOnly,
      autofocus: autofocus,
      onChanged: onChanged,
      focusNode: focusNode,
    );
  }

  /// 컨트롤러
  final TextEditingController? controller;

  /// 초기값
  final String? initialValue;

  /// 힌트 텍스트
  final String? hintText;

  /// 레이블 텍스트
  final String? labelText;

  /// 도움말 텍스트
  final String? helperText;

  /// 에러 텍스트
  final String? errorText;

  /// 최소 줄 수
  final int minLines;

  /// 최대 줄 수
  final int? maxLines;

  /// 최대 글자 수
  final int? maxLength;

  /// 글자 수 카운터 표시
  final bool showCounter;

  /// 활성화 여부
  final bool enabled;

  /// 읽기 전용
  final bool readOnly;

  /// 자동 포커스
  final bool autofocus;

  /// 텍스트 입력 액션
  final TextInputAction? textInputAction;

  /// 키보드 타입
  final TextInputType keyboardType;

  /// 입력 포맷터
  final List<TextInputFormatter>? inputFormatters;

  /// 변경 콜백
  final ValueChanged<String>? onChanged;

  /// 제출 콜백
  final ValueChanged<String>? onSubmitted;

  /// 포커스 노드
  final FocusNode? focusNode;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 배경색
  final Color? backgroundColor;

  /// 모서리 둥글기
  final BorderRadius? borderRadius;

  @override
  State<TossTextArea> createState() => _TossTextAreaState();
}

class _TossTextAreaState extends State<TossTextArea> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController(text: widget.initialValue);
    _focusNode = widget.focusNode ?? FocusNode();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    if (widget.focusNode == null) {
      _focusNode.dispose();
    }
    super.dispose();
  }

  void _onFocusChange() {
    setState(() {
      _isFocused = _focusNode.hasFocus;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final hasError = widget.errorText != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 레이블
        if (widget.labelText != null) ...[
          Text(
            widget.labelText!,
            style: TossTextStyle.caption(
              color: hasError ? colors.red500 : colors.grey700,
              weight: TossFontWeight.medium,
            ),
          ),
          const SizedBox(height: TossSpacing.xs),
        ],

        // 텍스트 영역
        Container(
          decoration: BoxDecoration(
            color: widget.enabled
                ? (widget.backgroundColor ?? colors.grey50)
                : colors.grey100,
            borderRadius: widget.borderRadius ?? TossRadius.borderMd,
            border: Border.all(
              color: hasError
                  ? colors.red500
                  : _isFocused
                      ? colors.primary
                      : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            enabled: widget.enabled,
            readOnly: widget.readOnly,
            autofocus: widget.autofocus,
            minLines: widget.minLines,
            maxLines: widget.maxLines,
            maxLength: widget.maxLength,
            textInputAction: widget.textInputAction,
            keyboardType: widget.keyboardType,
            inputFormatters: widget.inputFormatters,
            style: TossTextStyle.body(
              color: widget.enabled ? colors.grey900 : colors.grey500,
            ),
            decoration: InputDecoration(
              hintText: widget.hintText,
              hintStyle: TossTextStyle.body(color: colors.grey400),
              contentPadding: widget.padding ??
                  const EdgeInsets.all(TossSpacing.md),
              border: InputBorder.none,
              counterText: '',
            ),
            onChanged: (value) {
              setState(() {});
              widget.onChanged?.call(value);
            },
            onSubmitted: widget.onSubmitted,
          ),
        ),

        // 하단 영역 (도움말/에러 + 카운터)
        if (widget.helperText != null ||
            widget.errorText != null ||
            (widget.showCounter && widget.maxLength != null)) ...[
          const SizedBox(height: TossSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.errorText ?? widget.helperText ?? '',
                  style: TossTextStyle.caption(
                    color: hasError ? colors.red500 : colors.grey500,
                  ),
                ),
              ),
              if (widget.showCounter && widget.maxLength != null)
                Text(
                  '${_controller.text.length}/${widget.maxLength}',
                  style: TossTextStyle.caption(
                    color: _controller.text.length > widget.maxLength!
                        ? colors.red500
                        : colors.grey400,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
