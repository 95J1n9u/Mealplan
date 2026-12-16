import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../colors/toss_adaptive_colors.dart';
import '../animations/toss_duration.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 검색 필드 스타일
enum TossSearchFieldStyle {
  /// 기본 (둥근 모서리)
  rounded,

  /// 사각형
  rectangular,

  /// 언더라인
  underlined,
}

/// 토스 스타일 검색 필드
///
/// 검색 입력을 위한 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossSearchField(
///   hintText: '검색어를 입력하세요',
///   onChanged: (value) => search(value),
/// )
///
/// TossSearchField.withCancel(
///   controller: _controller,
///   onCancel: () => clearAndClose(),
/// )
/// ```
class TossSearchField extends StatefulWidget {
  const TossSearchField({
    super.key,
    this.controller,
    this.hintText = '검색',
    this.style = TossSearchFieldStyle.rounded,
    this.enabled = true,
    this.autofocus = false,
    this.showClearButton = true,
    this.showCancelButton = false,
    this.cancelText = '취소',
    this.leadingIcon,
    this.trailingWidget,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.onCancel,
    this.onTap,
    this.focusNode,
    this.backgroundColor,
    this.height = 44,
  });

  /// 취소 버튼 포함 검색 필드
  factory TossSearchField.withCancel({
    Key? key,
    TextEditingController? controller,
    String hintText = '검색',
    TossSearchFieldStyle style = TossSearchFieldStyle.rounded,
    bool enabled = true,
    bool autofocus = true,
    bool showClearButton = true,
    String cancelText = '취소',
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
    VoidCallback? onClear,
    required VoidCallback onCancel,
    FocusNode? focusNode,
    Color? backgroundColor,
  }) {
    return TossSearchField(
      key: key,
      controller: controller,
      hintText: hintText,
      style: style,
      enabled: enabled,
      autofocus: autofocus,
      showClearButton: showClearButton,
      showCancelButton: true,
      cancelText: cancelText,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onClear: onClear,
      onCancel: onCancel,
      focusNode: focusNode,
      backgroundColor: backgroundColor,
    );
  }

  /// 컨트롤러
  final TextEditingController? controller;

  /// 힌트 텍스트
  final String hintText;

  /// 스타일
  final TossSearchFieldStyle style;

  /// 활성화 여부
  final bool enabled;

  /// 자동 포커스
  final bool autofocus;

  /// 지우기 버튼 표시
  final bool showClearButton;

  /// 취소 버튼 표시
  final bool showCancelButton;

  /// 취소 텍스트
  final String cancelText;

  /// 좌측 아이콘
  final IconData? leadingIcon;

  /// 우측 위젯
  final Widget? trailingWidget;

  /// 변경 콜백
  final ValueChanged<String>? onChanged;

  /// 제출 콜백
  final ValueChanged<String>? onSubmitted;

  /// 지우기 콜백
  final VoidCallback? onClear;

  /// 취소 콜백
  final VoidCallback? onCancel;

  /// 탭 콜백 (읽기 전용 검색창에 사용)
  final VoidCallback? onTap;

  /// 포커스 노드
  final FocusNode? focusNode;

  /// 배경색
  final Color? backgroundColor;

  /// 높이
  final double height;

  @override
  State<TossSearchField> createState() => _TossSearchFieldState();
}

class _TossSearchFieldState extends State<TossSearchField> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  bool _isFocused = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController();
    _focusNode = widget.focusNode ?? FocusNode();
    _focusNode.addListener(_onFocusChange);
    _controller.addListener(_onTextChange);
    _hasText = _controller.text.isNotEmpty;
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

  void _onTextChange() {
    setState(() {
      _hasText = _controller.text.isNotEmpty;
    });
  }

  void _onClear() {
    _controller.clear();
    widget.onClear?.call();
    widget.onChanged?.call('');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: widget.onTap,
            child: Container(
              height: widget.height,
              decoration: _getDecoration(colors),
              child: Row(
                children: [
                  // 검색 아이콘
                  Padding(
                    padding: const EdgeInsets.only(left: TossSpacing.smMd),
                    child: Icon(
                      widget.leadingIcon ?? Icons.search,
                      size: 20,
                      color: colors.grey500,
                    ),
                  ),

                  // 텍스트 필드
                  Expanded(
                    child: widget.onTap != null
                        ? Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: TossSpacing.sm,
                            ),
                            child: Text(
                              widget.hintText,
                              style: TossTextStyle.body(color: colors.grey400),
                            ),
                          )
                        : TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            enabled: widget.enabled,
                            autofocus: widget.autofocus,
                            textInputAction: TextInputAction.search,
                            maxLines: 1,
                            expands: false,
                            style: TossTextStyle.body(color: colors.grey900),
                            decoration: InputDecoration(
                              hintText: widget.hintText,
                              hintStyle: TossTextStyle.body(color: colors.grey400),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: TossSpacing.sm,
                                vertical: 0,
                              ),
                              border: InputBorder.none,
                              isCollapsed: true,
                            ),
                            onChanged: widget.onChanged,
                            onSubmitted: widget.onSubmitted,
                          ),
                  ),

                  // 지우기 버튼
                  if (widget.showClearButton && _hasText)
                    GestureDetector(
                      onTap: _onClear,
                      child: Padding(
                        padding: const EdgeInsets.only(right: TossSpacing.sm),
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: colors.grey400,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),

                  // 트레일링 위젯
                  if (widget.trailingWidget != null) ...[
                    widget.trailingWidget!,
                    const SizedBox(width: TossSpacing.sm),
                  ],
                ],
              ),
            ),
          ),
        ),

        // 취소 버튼
        if (widget.showCancelButton) ...[
          AnimatedContainer(
            duration: TossDuration.fast,
            width: _isFocused || _hasText ? null : 0,
            child: AnimatedOpacity(
              duration: TossDuration.fast,
              opacity: _isFocused || _hasText ? 1 : 0,
              child: GestureDetector(
                onTap: () {
                  _onClear();
                  _focusNode.unfocus();
                  widget.onCancel?.call();
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: TossSpacing.sm),
                  child: Text(
                    widget.cancelText,
                    style: TossTextStyle.body(color: colors.primary),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  BoxDecoration _getDecoration(TossAdaptiveColors colors) {
    switch (widget.style) {
      case TossSearchFieldStyle.rectangular:
        return BoxDecoration(
          color: widget.backgroundColor ?? colors.grey100,
          borderRadius: TossRadius.borderSm,
          border: _isFocused
              ? Border.all(color: colors.primary, width: 1.5)
              : null,
        );

      case TossSearchFieldStyle.underlined:
        return BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: _isFocused ? colors.primary : colors.grey200,
              width: _isFocused ? 2 : 1,
            ),
          ),
        );

      default:
        return BoxDecoration(
          color: widget.backgroundColor ?? colors.grey100,
          borderRadius: BorderRadius.circular(widget.height / 2),
          border: _isFocused
              ? Border.all(color: colors.primary, width: 1.5)
              : null,
        );
    }
  }
}

/// 검색 결과 없음 위젯
class TossSearchEmpty extends StatelessWidget {
  const TossSearchEmpty({
    super.key,
    this.query,
    this.message,
    this.icon,
  });

  /// 검색어
  final String? query;

  /// 메시지
  final String? message;

  /// 아이콘
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final displayMessage = message ??
        (query != null ? "'$query' 검색 결과가 없어요" : '검색 결과가 없어요');

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon ?? Icons.search_off,
            size: 48,
            color: colors.grey300,
          ),
          const SizedBox(height: TossSpacing.md),
          Text(
            displayMessage,
            style: TossTextStyle.body(color: colors.grey500),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
