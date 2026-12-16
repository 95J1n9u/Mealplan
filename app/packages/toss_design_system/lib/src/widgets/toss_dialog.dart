import 'package:material_ui/material_ui.dart';
import '../colors/toss_adaptive_colors.dart';
import '../colors/toss_colors.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';
import 'toss_button.dart';
import 'gap.dart';

/// 다이얼로그 barrier 색상 (라이트/다크 대응)
Color _barrierColor(BuildContext context) {
  return Colors.black.withValues(
    alpha: Theme.of(context).brightness == Brightness.dark ? 0.8 : 0.5,
  );
}

/// 다이얼로그 decoration (토스 스타일: 보더 없음, 그림자 없음)
BoxDecoration _dialogDecoration(TossAdaptiveColors colors) {
  return BoxDecoration(
    color: colors.layeredBackground,
    borderRadius: BorderRadius.circular(20),
  );
}

/// 토스 스타일 다이얼로그
///
/// 좌정렬 Title + Description + Content + Row/Stack 버튼
///
/// ```dart
/// TossDialog.confirm(
///   context,
///   title: '정말 삭제할까요?',
///   message: '삭제하면 되돌릴 수 없어요.',
///   confirmText: '삭제할게요',
///   isDestructive: true,
/// );
/// ```
class TossDialog extends StatelessWidget {
  const TossDialog({
    super.key,
    this.icon,
    this.title,
    this.message,
    this.content,
    required this.actions,
    this.useStackButtons = false,
  });

  final Widget? icon;
  final String? title;
  final String? message;
  final Widget? content;
  final List<Widget> actions;
  final bool useStackButtons;

  /// 알림 다이얼로그 (확인 버튼만)
  static Future<void> alert(
    BuildContext context, {
    Widget? icon,
    String? title,
    String? message,
    Widget? content,
    String confirmText = '확인',
    VoidCallback? onConfirm,
  }) {
    return _showAnimatedDialog<void>(
      context: context,
      barrierDismissible: false,
      child: TossDialog(
        icon: icon,
        title: title,
        message: message,
        content: content,
        actions: [
          TossButton.primary(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
            onPressed: () {
              Navigator.pop(context);
              onConfirm?.call();
            },
            child: Text(confirmText),
          ),
        ],
      ),
    );
  }

  /// 확인 다이얼로그 (취소/확인) — Row 배열
  static Future<bool?> confirm(
    BuildContext context, {
    Widget? icon,
    String? title,
    String? message,
    Widget? content,
    String cancelText = '취소',
    String confirmText = '확인',
    bool isDestructive = false,
    VoidCallback? onCancel,
    VoidCallback? onConfirm,
  }) {
    return _showAnimatedDialog<bool>(
      context: context,
      barrierDismissible: false,
      child: TossDialog(
        icon: icon,
        title: title,
        message: message,
        content: content,
        actions: [
          TossButton.secondary(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
            onPressed: () {
              Navigator.pop(context, false);
              onCancel?.call();
            },
            child: Text(cancelText),
          ),
          Gap.sm,
          Expanded(
            child: isDestructive
                ? TossButton.danger(
                    height: 50,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                    onPressed: () {
                      Navigator.pop(context, true);
                      onConfirm?.call();
                    },
                    child: Text(confirmText),
                  )
                : TossButton.primary(
                    height: 50,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                    onPressed: () {
                      Navigator.pop(context, true);
                      onConfirm?.call();
                    },
                    child: Text(confirmText),
                  ),
          ),
        ],
      ),
    );
  }

  /// Scale + Fade 애니메이션 다이얼로그 (토스 스타일)
  static Future<T?> _showAnimatedDialog<T>({
    required BuildContext context,
    required Widget child,
    bool barrierDismissible = true,
  }) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: '',
      barrierColor: _barrierColor(context),
      transitionDuration: const Duration(milliseconds: 200),
      transitionBuilder: (ctx, anim, anim2, dialogChild) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.85, end: 1.0).animate(curved),
            child: dialogChild,
          ),
        );
      },
      pageBuilder: (ctx, _, __) => child,
    );
  }

  /// 성공 다이얼로그
  static Future<void> success(
    BuildContext context, {
    String? title,
    String? message,
    String confirmText = '확인',
    VoidCallback? onConfirm,
  }) {
    return alert(
      context,
      icon: Container(
        width: 64,
        height: 64,
        decoration: const BoxDecoration(
          color: TossColors.green100,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.check,
          color: TossColors.green500,
          size: 32,
        ),
      ),
      title: title,
      message: message,
      confirmText: confirmText,
      onConfirm: onConfirm,
    );
  }

  /// 에러 다이얼로그
  static Future<void> error(
    BuildContext context, {
    String? title,
    String? message,
    String confirmText = '확인',
    VoidCallback? onConfirm,
  }) {
    return alert(
      context,
      icon: Container(
        width: 64,
        height: 64,
        decoration: const BoxDecoration(
          color: TossColors.red100,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.close,
          color: TossColors.red500,
          size: 32,
        ),
      ),
      title: title,
      message: message,
      confirmText: confirmText,
      onConfirm: onConfirm,
    );
  }

  /// 커스텀 다이얼로그 표시
  static Future<T?> show<T>(
    BuildContext context, {
    required Widget child,
    bool barrierDismissible = true,
  }) {
    final colors = context.tossColors;

    return _showAnimatedDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: TossSpacing.lg),
          decoration: _dialogDecoration(colors),
          child: Material(
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, TossSpacing.lg, 16, 16),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: TossSpacing.lg),
        decoration: _dialogDecoration(colors),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, TossSpacing.lg, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Icon
                if (icon != null) ...[
                  Center(child: icon!),
                  Gap.md,
                ],

                // Title (좌정렬)
                if (title != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      title!,
                      style: TossTextStyle.t5(
                        color: colors.grey900,
                        weight: TossFontWeight.bold,
                      ).copyWith(fontSize: 18),
                    ),
                  ),
                  Gap.sm,
                ],

                // Description (좌정렬, 회색)
                if (message != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      message!,
                      style: TossTextStyle.body(color: colors.grey500)
                          .copyWith(fontSize: 15),
                    ),
                  ),
                ],

                // Custom content
                if (content != null) ...[
                  Gap.md,
                  content!,
                ],

                // Actions
                Gap.lg,
                if (useStackButtons)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: actions,
                  )
                else
                  Row(
                    children: actions.map((action) {
                      if (action is Expanded) return action;
                      if (action is Gap || action is SizedBox) return action;
                      return Expanded(child: action);
                    }).toList(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 입력 다이얼로그
class TossInputDialog extends StatefulWidget {
  const TossInputDialog({
    super.key,
    this.title,
    this.message,
    this.initialValue,
    this.hint,
    this.maxLength,
    this.keyboardType,
    this.cancelText = '취소',
    this.confirmText = '확인',
    this.validator,
  });

  final String? title;
  final String? message;
  final String? initialValue;
  final String? hint;
  final int? maxLength;
  final TextInputType? keyboardType;
  final String cancelText;
  final String confirmText;
  final String? Function(String)? validator;

  /// 입력 다이얼로그 표시
  static Future<String?> show(
    BuildContext context, {
    String? title,
    String? message,
    String? initialValue,
    String? hint,
    int? maxLength,
    TextInputType? keyboardType,
    String cancelText = '취소',
    String confirmText = '확인',
    String? Function(String)? validator,
  }) {
    return TossDialog._showAnimatedDialog<String>(
      context: context,
      barrierDismissible: false,
      child: TossInputDialog(
        title: title,
        message: message,
        initialValue: initialValue,
        hint: hint,
        maxLength: maxLength,
        keyboardType: keyboardType,
        cancelText: cancelText,
        confirmText: confirmText,
        validator: validator,
      ),
    );
  }

  @override
  State<TossInputDialog> createState() => _TossInputDialogState();
}

class _TossInputDialogState extends State<TossInputDialog> {
  late TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleConfirm() {
    if (widget.validator != null) {
      final error = widget.validator!(_controller.text);
      if (error != null) {
        setState(() => _errorText = error);
        return;
      }
    }
    Navigator.pop(context, _controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: TossSpacing.lg),
        decoration: _dialogDecoration(colors),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, TossSpacing.lg, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title (좌정렬)
                if (widget.title != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      widget.title!,
                      style: TossTextStyle.t6(
                        color: colors.grey900,
                        weight: TossFontWeight.semiBold,
                      ),
                    ),
                  ),
                  Gap.sm,
                ],

                // Message (좌정렬)
                if (widget.message != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      widget.message!,
                      style: TossTextStyle.body(color: colors.grey500),
                    ),
                  ),
                  Gap.md,
                ],

                // TextField
                TextField(
                  controller: _controller,
                  maxLength: widget.maxLength,
                  keyboardType: widget.keyboardType,
                  autofocus: true,
                  style: TossTextStyle.body(color: colors.grey900),
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    hintStyle: TossTextStyle.body(color: colors.grey400),
                    errorText: _errorText,
                    counterText: '',
                    filled: true,
                    fillColor: colors.floatBackground,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          BorderSide(color: colors.primary, width: 1.5),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                          color: TossColors.red500, width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: TossSpacing.md,
                      vertical: TossSpacing.smMd,
                    ),
                  ),
                  onChanged: (_) {
                    if (_errorText != null) {
                      setState(() => _errorText = null);
                    }
                  },
                  onSubmitted: (_) => _handleConfirm(),
                ),

                // Actions
                Gap.lg,
                Row(
                  children: [
                    Expanded(
                      child: TossButton.secondary(
                        onPressed: () => Navigator.pop(context),
                        child: Text(widget.cancelText),
                      ),
                    ),
                    Gap.sm,
                    Expanded(
                      flex: 2,
                      child: TossButton.primary(
                        onPressed: _handleConfirm,
                        child: Text(widget.confirmText),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
