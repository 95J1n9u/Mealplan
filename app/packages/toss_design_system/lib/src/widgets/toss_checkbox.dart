import 'package:material_ui/material_ui.dart';
import '../colors/toss_colors.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 토스 스타일 체크박스
///
/// ```dart
/// TossCheckbox(
///   value: isChecked,
///   onChanged: (value) => setState(() => isChecked = value),
/// )
///
/// TossCheckbox(
///   value: isAgreed,
///   label: '이용약관에 동의합니다',
///   onChanged: (value) {},
/// )
/// ```
class TossCheckbox extends StatefulWidget {
  const TossCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.labelWidget,
    this.enabled = true,
    this.size = 24,
    this.activeColor,
    this.checkColor,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final Widget? labelWidget;
  final bool enabled;
  final double size;
  final Color? activeColor;
  final Color? checkColor;

  @override
  State<TossCheckbox> createState() => _TossCheckboxState();
}

class _TossCheckboxState extends State<TossCheckbox>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: TossDuration.fast,
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.9), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 0.9, end: 1.0), weight: 50),
    ]).animate(CurvedAnimation(
      parent: _controller,
      curve: TossCurves.ease,
    ));

    if (widget.value) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(TossCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      if (widget.value) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (widget.enabled && widget.onChanged != null) {
      widget.onChanged!(!widget.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    final fillColor = !widget.enabled
        ? (widget.value ? colors.grey300 : colors.grey100)
        : widget.value
            ? (widget.activeColor ?? colors.primary)
            : colors.background;

    final borderColor = !widget.enabled
        ? colors.grey300
        : widget.value
            ? (widget.activeColor ?? colors.primary)
            : colors.grey300;

    return GestureDetector(
      onTap: _handleTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return Transform.scale(
                scale: _scaleAnimation.value,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    color: fillColor,
                    borderRadius: BorderRadius.circular(TossRadius.xs),
                    border: Border.all(
                      color: borderColor,
                      width: 1.5,
                    ),
                  ),
                  child: widget.value
                      ? Center(
                          child: Icon(
                            Icons.check,
                            size: widget.size * 0.7,
                            color: widget.checkColor ?? TossColors.white,
                          ),
                        )
                      : null,
                ),
              );
            },
          ),
          if (widget.label != null || widget.labelWidget != null) ...[
            const SizedBox(width: TossSpacing.sm),
            Flexible(
              child: widget.labelWidget ??
                  Text(
                    widget.label!,
                    style: TossTextStyle.body(
                      color: widget.enabled ? colors.grey900 : colors.grey400,
                    ),
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 원형 체크박스 (라디오 버튼 스타일)
class TossCircleCheckbox extends StatelessWidget {
  const TossCircleCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.enabled = true,
    this.size = 24,
    this.activeColor,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final bool enabled;
  final double size;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? () => onChanged?.call(!value) : null,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: TossDuration.fast,
            curve: TossCurves.ease,
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: value
                  ? (activeColor ?? TossColors.blue500)
                  : TossColors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: value
                    ? (activeColor ?? TossColors.blue500)
                    : TossColors.grey300,
                width: 1.5,
              ),
            ),
            child: value
                ? Center(
                    child: Icon(
                      Icons.check,
                      size: size * 0.6,
                      color: TossColors.white,
                    ),
                  )
                : null,
          ),
          if (label != null) ...[
            const SizedBox(width: TossSpacing.sm),
            Text(
              label!,
              style: TossTextStyle.body(
                color: enabled ? TossColors.grey900 : TossColors.grey400,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
