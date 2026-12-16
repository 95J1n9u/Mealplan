import 'package:material_ui/material_ui.dart';
import '../colors/toss_colors.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';

/// 토스 스타일 스위치 (토글)
///
/// 다크모드를 지원하며, context.tossColors를 통해 적응형 색상을 사용합니다.
///
/// ```dart
/// TossSwitch(
///   value: isEnabled,
///   onChanged: (value) => setState(() => isEnabled = value),
/// )
///
/// TossSwitch(
///   value: isNotificationOn,
///   label: '알림 받기',
///   onChanged: (value) {},
/// )
/// ```
class TossSwitch extends StatefulWidget {
  const TossSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.labelWidget,
    this.enabled = true,
    this.activeColor,
    this.inactiveColor,
    this.thumbColor,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final Widget? labelWidget;
  final bool enabled;
  final Color? activeColor;
  final Color? inactiveColor;
  final Color? thumbColor;

  @override
  State<TossSwitch> createState() => _TossSwitchState();
}

class _TossSwitchState extends State<TossSwitch>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Alignment> _alignmentAnimation;

  static const double _width = 51;
  static const double _height = 31;
  static const double _thumbSize = 27;
  static const double _thumbPadding = 2;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: TossDuration.fast,
    );

    _alignmentAnimation = AlignmentTween(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: TossCurves.expo,
    ));

    if (widget.value) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(TossSwitch oldWidget) {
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

    return GestureDetector(
      onTap: _handleTap,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: widget.enabled ? 1.0 : 0.5,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Label (왼쪽에 배치)
            if (widget.label != null || widget.labelWidget != null) ...[
              Flexible(
                child: widget.labelWidget ??
                    Text(
                      widget.label!,
                      style: TossTextStyle.body(
                        color: widget.enabled
                            ? colors.grey900
                            : colors.grey400,
                      ),
                    ),
              ),
              const SizedBox(width: TossSpacing.sm),
            ],

            // Switch
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final inactiveColor = widget.inactiveColor ?? colors.grey200;
                final activeColor = widget.activeColor ?? colors.primary;
                final bgColor = Color.lerp(
                  inactiveColor,
                  activeColor,
                  _controller.value,
                );

                return Container(
                  width: _width,
                  height: _height,
                  padding: const EdgeInsets.all(_thumbPadding),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(_height / 2),
                  ),
                  child: Align(
                    alignment: _alignmentAnimation.value,
                    child: Container(
                      width: _thumbSize,
                      height: _thumbSize,
                      decoration: BoxDecoration(
                        color: widget.thumbColor ?? TossColors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: TossColors.black.withValues(alpha: 0.1),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
