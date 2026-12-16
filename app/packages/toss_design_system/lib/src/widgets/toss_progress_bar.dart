import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';

/// 토스 스타일 프로그레스 바
///
/// 다크모드를 지원하며, context.tossColors를 통해 적응형 색상을 사용합니다.
///
/// ```dart
/// TossProgressBar(value: 0.7)
///
/// TossProgressBar(
///   value: 0.45,
///   label: '진행률',
///   showPercentage: true,
/// )
///
/// TossProgressBar.stepped(
///   currentStep: 2,
///   totalSteps: 5,
/// )
/// ```
class TossProgressBar extends StatelessWidget {
  const TossProgressBar({
    super.key,
    required this.value,
    this.color,
    this.backgroundColor,
    this.height = 8,
    this.borderRadius,
    this.label,
    this.showPercentage = false,
    this.animated = true,
  })  : _isStep = false,
        _currentStep = 0,
        _totalSteps = 0;

  /// 단계별 프로그레스 바
  const TossProgressBar.stepped({
    super.key,
    required int currentStep,
    required int totalSteps,
    this.color,
    this.backgroundColor,
    this.height = 8,
    this.borderRadius,
    this.label,
    this.showPercentage = false,
    this.animated = true,
  })  : _isStep = true,
        _currentStep = currentStep,
        _totalSteps = totalSteps,
        value = totalSteps > 0 ? currentStep / totalSteps : 0;

  /// 진행률 (0.0 ~ 1.0)
  final double value;

  /// 프로그레스 바 색상 (기본: blue500)
  final Color? color;

  /// 배경 색상
  final Color? backgroundColor;

  /// 높이
  final double height;

  /// 모서리 반경
  final BorderRadius? borderRadius;

  /// 상단 라벨 텍스트
  final String? label;

  /// 퍼센트 표시 여부
  final bool showPercentage;

  /// 애니메이션 여부
  final bool animated;

  final bool _isStep;
  final int _currentStep;
  final int _totalSteps;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final clampedValue = value.clamp(0.0, 1.0);
    final progressColor = color ?? colors.primary;
    final bgColor = backgroundColor ?? colors.grey100;
    final radius = borderRadius ?? BorderRadius.circular(height / 2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Label + Percentage
        if (label != null || showPercentage) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (label != null)
                Text(
                  label!,
                  style: TossTextStyle.caption(
                    color: colors.grey700,
                  ),
                ),
              if (showPercentage)
                Text(
                  _isStep
                      ? '$_currentStep/$_totalSteps'
                      : '${(clampedValue * 100).round()}%',
                  style: TossTextStyle.caption(
                    color: colors.grey500,
                  ),
                ),
            ],
          ),
          const SizedBox(height: TossSpacing.xs),
        ],

        // Progress bar
        if (_isStep && _totalSteps > 0)
          _buildSteppedBar(
            context,
            progressColor: progressColor,
            bgColor: bgColor,
            radius: radius,
          )
        else
          _buildContinuousBar(
            clampedValue: clampedValue,
            progressColor: progressColor,
            bgColor: bgColor,
            radius: radius,
          ),
      ],
    );
  }

  Widget _buildContinuousBar({
    required double clampedValue,
    required Color progressColor,
    required Color bgColor,
    required BorderRadius radius,
  }) {
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            // Background
            Container(
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: radius,
              ),
            ),
            // Fill
            AnimatedFractionallySizedBox(
              duration: animated ? TossDuration.normal : Duration.zero,
              curve: TossCurves.ease,
              alignment: Alignment.centerLeft,
              widthFactor: clampedValue,
              child: Container(
                decoration: BoxDecoration(
                  color: progressColor,
                  borderRadius: radius,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSteppedBar(
    BuildContext context, {
    required Color progressColor,
    required Color bgColor,
    required BorderRadius radius,
  }) {
    return Row(
      children: List.generate(_totalSteps, (index) {
        final isActive = index < _currentStep;
        final isFirst = index == 0;
        final isLast = index == _totalSteps - 1;

        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              left: isFirst ? 0 : 2,
              right: isLast ? 0 : 2,
            ),
            child: AnimatedContainer(
              duration: animated ? TossDuration.normal : Duration.zero,
              curve: TossCurves.ease,
              height: height,
              decoration: BoxDecoration(
                color: isActive ? progressColor : bgColor,
                borderRadius: BorderRadius.horizontal(
                  left: isFirst
                      ? Radius.circular(height / 2)
                      : Radius.circular(height / 4),
                  right: isLast
                      ? Radius.circular(height / 2)
                      : Radius.circular(height / 4),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
