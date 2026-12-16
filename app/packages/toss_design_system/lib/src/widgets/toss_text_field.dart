import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 토스 스타일 텍스트 필드
///
/// 다크모드를 지원하며, context.tossColors를 통해 적응형 색상을 사용합니다.
///
/// ```dart
/// TossTextField(
///   label: '이름',
///   hint: '이름을 입력하세요',
///   onChanged: (value) {},
/// )
///
/// TossTextField(
///   label: '이메일',
///   hint: 'example@email.com',
///   errorText: '올바른 이메일을 입력하세요',
///   keyboardType: TextInputType.emailAddress,
/// )
/// ```
class TossTextField extends StatefulWidget {
  const TossTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.helperText,
    this.errorText,
    this.prefix,
    this.suffix,
    this.obscureText = false,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.showClearButton = true,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.focusNode,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? helperText;
  final String? errorText;
  final Widget? prefix;
  final Widget? suffix;
  final bool obscureText;
  final bool enabled;
  final bool readOnly;
  final bool autofocus;
  final bool showClearButton;
  final int? maxLength;
  final int maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final FocusNode? focusNode;

  @override
  State<TossTextField> createState() => _TossTextFieldState();
}

class _TossTextFieldState extends State<TossTextField> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  bool _isFocused = false;
  bool _isObscured = true;

  bool get _hasError => widget.errorText != null && widget.errorText!.isNotEmpty;
  bool get _hasText => _controller.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController();
    _focusNode = widget.focusNode ?? FocusNode();
    _focusNode.addListener(_onFocusChanged);
    _controller.addListener(_onTextChanged);
  }

  void _onFocusChanged() {
    setState(() {
      _isFocused = _focusNode.hasFocus;
    });
  }

  void _onTextChanged() {
    setState(() {});
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _controller.removeListener(_onTextChanged);
    if (widget.controller == null) {
      _controller.dispose();
    }
    if (widget.focusNode == null) {
      _focusNode.dispose();
    }
    super.dispose();
  }

  void _clearText() {
    _controller.clear();
    widget.onChanged?.call('');
  }

  void _toggleObscure() {
    setState(() {
      _isObscured = !_isObscured;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    // 적응형 색상 계산
    final borderColor = !widget.enabled
        ? colors.grey200
        : _hasError
            ? colors.red500
            : _isFocused
                ? colors.primary
                : colors.grey200;

    final backgroundColor = !widget.enabled ? colors.grey50 : colors.background;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 라벨
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: TossTextStyle.label(
              color: _hasError ? colors.red500 : colors.grey700,
              weight: TossFontWeight.medium,
            ),
          ),
          const SizedBox(height: TossSpacing.xs),
        ],

        // 입력 필드
        AnimatedContainer(
          duration: TossDuration.fast,
          curve: TossCurves.ease,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(TossRadius.md),
            border: Border.all(
              color: borderColor,
              width: _isFocused || _hasError ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              if (widget.prefix != null)
                Padding(
                  padding: const EdgeInsets.only(left: TossSpacing.md),
                  child: widget.prefix,
                ),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  obscureText: widget.obscureText && _isObscured,
                  enabled: widget.enabled,
                  readOnly: widget.readOnly,
                  autofocus: widget.autofocus,
                  maxLength: widget.maxLength,
                  maxLines: widget.obscureText ? 1 : widget.maxLines,
                  minLines: widget.minLines,
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  inputFormatters: widget.inputFormatters,
                  style: TossTextStyle.body(
                    color: widget.enabled ? colors.grey900 : colors.grey400,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    hintStyle: TossTextStyle.body(color: colors.grey400),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: TossSpacing.md,
                      vertical: TossSpacing.smMd,
                    ),
                    counterText: '',
                    isDense: true,
                  ),
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  onTap: widget.onTap,
                ),
              ),
              if (_hasText && widget.showClearButton && widget.enabled && !widget.readOnly) ...[
                if (widget.obscureText)
                  _buildIconButton(
                    icon: _isObscured ? Icons.visibility_off : Icons.visibility,
                    color: colors.grey400,
                    onTap: _toggleObscure,
                  )
                else
                  _buildIconButton(
                    icon: Icons.cancel,
                    color: colors.grey400,
                    onTap: _clearText,
                  ),
              ],
              if (widget.suffix != null)
                Padding(
                  padding: const EdgeInsets.only(right: TossSpacing.md),
                  child: widget.suffix,
                ),
            ],
          ),
        ),

        // Helper/Error text
        if (widget.errorText != null || widget.helperText != null) ...[
          const SizedBox(height: TossSpacing.xs),
          Text(
            widget.errorText ?? widget.helperText ?? '',
            style: TossTextStyle.caption(
              color: _hasError ? colors.red500 : colors.grey500,
            ),
          ),
        ],

        // Character counter
        if (widget.maxLength != null) ...[
          const SizedBox(height: TossSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${_controller.text.length}/${widget.maxLength}',
              style: TossTextStyle.caption(color: colors.grey400),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildIconButton({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: TossSpacing.sm),
        child: Icon(icon, size: 20, color: color),
      ),
    );
  }
}
