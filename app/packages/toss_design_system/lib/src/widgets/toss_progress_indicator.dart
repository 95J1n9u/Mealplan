import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';

/// 토스 스타일 원형 진행 표시기
///
/// 원형으로 진행률을 표시하는 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossCircularProgress(
///   value: 0.75,
///   size: 100,
///   showPercentage: true,
/// )
///
/// TossCircularProgress.countdown(
///   value: 0.5,
///   size: 80,
///   label: '30초',
/// )
/// ```
class TossCircularProgress extends StatelessWidget {
  const TossCircularProgress({
    super.key,
    required this.value,
    this.size = 80,
    this.strokeWidth = 8,
    this.backgroundColor,
    this.progressColor,
    this.showPercentage = false,
    this.label,
    this.child,
  });

  /// 카운트다운 스타일
  factory TossCircularProgress.countdown({
    Key? key,
    required double value,
    double size = 80,
    String? label,
    Color? progressColor,
  }) {
    return TossCircularProgress(
      key: key,
      value: value,
      size: size,
      strokeWidth: 6,
      progressColor: progressColor,
      label: label,
    );
  }

  /// 점수 표시
  factory TossCircularProgress.score({
    Key? key,
    required int score,
    int maxScore = 100,
    double size = 100,
    Color? progressColor,
  }) {
    return TossCircularProgress(
      key: key,
      value: score / maxScore,
      size: size,
      strokeWidth: 10,
      progressColor: progressColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Builder(
            builder: (context) {
              final colors = context.tossColors;
              return Text(
                '$score',
                style: TossTextStyle.t2(
                  color: colors.grey900,
                  weight: TossFontWeight.bold,
                ),
              );
            },
          ),
          Builder(
            builder: (context) {
              final colors = context.tossColors;
              return Text(
                '/ $maxScore',
                style: TossTextStyle.caption(color: colors.grey400),
              );
            },
          ),
        ],
      ),
    );
  }

  /// 진행률 (0.0 ~ 1.0)
  final double value;

  /// 크기
  final double size;

  /// 선 두께
  final double strokeWidth;

  /// 배경색
  final Color? backgroundColor;

  /// 진행색
  final Color? progressColor;

  /// 퍼센트 표시
  final bool showPercentage;

  /// 레이블
  final String? label;

  /// 중앙 위젯
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final bgColor = backgroundColor ?? colors.grey100;
    final fgColor = progressColor ?? colors.primary;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 배경 원
          CustomPaint(
            size: Size(size, size),
            painter: _CircularProgressPainter(
              value: 1.0,
              strokeWidth: strokeWidth,
              color: bgColor,
            ),
          ),
          // 진행 원
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
            duration: TossDuration.slow,
            curve: TossCurves.ease,
            builder: (context, animatedValue, _) {
              return CustomPaint(
                size: Size(size, size),
                painter: _CircularProgressPainter(
                  value: animatedValue,
                  strokeWidth: strokeWidth,
                  color: fgColor,
                ),
              );
            },
          ),
          // 중앙 콘텐츠
          if (child != null)
            child!
          else if (showPercentage)
            Text(
              '${(value * 100).toInt()}%',
              style: TossTextStyle.t4(
                color: colors.grey900,
                weight: TossFontWeight.bold,
              ),
            )
          else if (label != null)
            Text(
              label!,
              style: TossTextStyle.body(
                color: colors.grey700,
                weight: TossFontWeight.medium,
              ),
            ),
        ],
      ),
    );
  }
}

/// 원형 진행 페인터
class _CircularProgressPainter extends CustomPainter {
  _CircularProgressPainter({
    required this.value,
    required this.strokeWidth,
    required this.color,
  });

  final double value;
  final double strokeWidth;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * value,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_CircularProgressPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.color != color;
  }
}

/// 단계별 진행 표시기
class TossStepProgress extends StatelessWidget {
  const TossStepProgress({
    super.key,
    required this.currentStep,
    required this.steps,
    this.showLabels = true,
    this.showIcons = true,
    this.compact = false,
  });

  /// 현재 단계 (0부터 시작)
  final int currentStep;

  /// 단계 목록
  final List<TossProgressStep> steps;

  /// 레이블 표시
  final bool showLabels;

  /// 아이콘 표시
  final bool showIcons;

  /// 컴팩트 모드
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    if (compact) {
      return _buildCompactProgress(context);
    }

    return Column(
      children: [
        // 진행 바
        Row(
          children: List.generate(steps.length * 2 - 1, (index) {
            if (index.isOdd) {
              final stepIndex = index ~/ 2;
              final isCompleted = stepIndex < currentStep;

              return Expanded(
                child: Container(
                  height: 2,
                  color: isCompleted ? colors.primary : colors.grey200,
                ),
              );
            }

            final stepIndex = index ~/ 2;
            final step = steps[stepIndex];
            final isCompleted = stepIndex < currentStep;
            final isActive = stepIndex == currentStep;

            return _buildStepIndicator(
              context,
              step,
              stepIndex,
              isCompleted: isCompleted,
              isActive: isActive,
            );
          }),
        ),

        // 레이블
        if (showLabels) ...[
          const SizedBox(height: TossSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: steps.asMap().entries.map((entry) {
              final index = entry.key;
              final step = entry.value;
              final isActive = index == currentStep;
              final isCompleted = index < currentStep;

              return Expanded(
                child: Text(
                  step.label,
                  textAlign: TextAlign.center,
                  style: TossTextStyle.caption(
                    color: isActive
                        ? colors.primary
                        : isCompleted
                            ? colors.grey700
                            : colors.grey400,
                    weight: isActive ? TossFontWeight.bold : TossFontWeight.regular,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }

  Widget _buildCompactProgress(BuildContext context) {
    final colors = context.tossColors;
    final progress = (currentStep + 1) / steps.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              steps[currentStep].label,
              style: TossTextStyle.body(
                color: colors.grey900,
                weight: TossFontWeight.medium,
              ),
            ),
            Text(
              '${currentStep + 1}/${steps.length}',
              style: TossTextStyle.caption(
                color: colors.primary,
                weight: TossFontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: TossSpacing.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: progress,
            backgroundColor: colors.grey100,
            valueColor: AlwaysStoppedAnimation(colors.primary),
            minHeight: 4,
          ),
        ),
      ],
    );
  }

  Widget _buildStepIndicator(
    BuildContext context,
    TossProgressStep step,
    int index, {
    required bool isCompleted,
    required bool isActive,
  }) {
    final colors = context.tossColors;

    Color backgroundColor;
    Widget icon;

    if (isCompleted) {
      backgroundColor = colors.primary;
      icon = const Icon(Icons.check, size: 16, color: Colors.white);
    } else if (isActive) {
      backgroundColor = colors.primary;
      icon = showIcons && step.icon != null
          ? Icon(step.icon, size: 16, color: Colors.white)
          : Text(
              '${index + 1}',
              style: TossTextStyle.caption(
                color: Colors.white,
                weight: TossFontWeight.bold,
              ),
            );
    } else {
      backgroundColor = colors.grey200;
      icon = showIcons && step.icon != null
          ? Icon(step.icon, size: 16, color: colors.grey500)
          : Text(
              '${index + 1}',
              style: TossTextStyle.caption(
                color: colors.grey500,
                weight: TossFontWeight.medium,
              ),
            );
    }

    return AnimatedContainer(
      duration: TossDuration.normal,
      curve: TossCurves.ease,
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
      ),
      child: Center(child: icon),
    );
  }
}

/// 진행 단계 정보
class TossProgressStep {
  const TossProgressStep({
    required this.label,
    this.icon,
    this.description,
  });

  /// 레이블
  final String label;

  /// 아이콘
  final IconData? icon;

  /// 설명
  final String? description;
}

/// 목표 달성률 표시기
class TossGoalProgress extends StatelessWidget {
  const TossGoalProgress({
    super.key,
    required this.current,
    required this.goal,
    this.label,
    this.unit = '',
    this.showRemaining = true,
  });

  /// 현재 값
  final double current;

  /// 목표 값
  final double goal;

  /// 레이블
  final String? label;

  /// 단위
  final String unit;

  /// 남은 양 표시
  final bool showRemaining;

  String _formatNumber(double value) {
    if (value >= 10000) {
      return '${(value / 10000).toStringAsFixed(1)}만';
    }
    return value.toInt().toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
        );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final progress = (current / goal).clamp(0.0, 1.0);
    final isComplete = current >= goal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 헤더
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (label != null)
              Text(
                label!,
                style: TossTextStyle.body(
                  color: colors.grey700,
                  weight: TossFontWeight.medium,
                ),
              ),
            Text(
              '${(progress * 100).toInt()}%',
              style: TossTextStyle.body(
                color: isComplete ? colors.green500 : colors.primary,
                weight: TossFontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: TossSpacing.sm),

        // 진행 바
        Stack(
          children: [
            Container(
              height: 8,
              decoration: BoxDecoration(
                color: colors.grey100,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            AnimatedContainer(
              duration: TossDuration.slow,
              curve: TossCurves.ease,
              height: 8,
              width: double.infinity,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress,
                child: Container(
                  decoration: BoxDecoration(
                    color: isComplete ? colors.green500 : colors.primary,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: TossSpacing.xs),

        // 하단 정보
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${_formatNumber(current)}$unit',
              style: TossTextStyle.caption(
                color: colors.grey700,
                weight: TossFontWeight.medium,
              ),
            ),
            if (showRemaining && !isComplete)
              Text(
                '${_formatNumber(goal - current)}$unit 남음',
                style: TossTextStyle.caption(color: colors.grey400),
              )
            else
              Text(
                '목표 ${_formatNumber(goal)}$unit',
                style: TossTextStyle.caption(color: colors.grey400),
              ),
          ],
        ),
      ],
    );
  }
}

/// 다중 진행 표시기 (복수 항목 비교)
class TossMultiProgress extends StatelessWidget {
  const TossMultiProgress({
    super.key,
    required this.items,
    this.showValues = true,
  });

  /// 진행 항목들
  final List<TossProgressItem> items;

  /// 값 표시
  final bool showValues;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final maxValue = items.map((e) => e.value).reduce((a, b) => a > b ? a : b);

    return Column(
      children: items.asMap().entries.map((entry) {
        final index = entry.key;
        final item = entry.value;
        final percentage = maxValue > 0 ? item.value / maxValue : 0.0;

        return Padding(
          padding: EdgeInsets.only(
            bottom: index < items.length - 1 ? TossSpacing.sm : 0,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 80,
                child: Text(
                  item.label,
                  style: TossTextStyle.body(
                    color: colors.grey700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: TossSpacing.sm),
              Expanded(
                child: Stack(
                  children: [
                    Container(
                      height: 24,
                      decoration: BoxDecoration(
                        color: colors.grey100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    AnimatedContainer(
                      duration: TossDuration.slow,
                      curve: TossCurves.ease,
                      height: 24,
                      width: double.infinity,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: percentage,
                        child: Container(
                          decoration: BoxDecoration(
                            color: item.color ?? colors.primary,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (showValues) ...[
                const SizedBox(width: TossSpacing.sm),
                SizedBox(
                  width: 60,
                  child: Text(
                    item.formattedValue ?? item.value.toString(),
                    style: TossTextStyle.body(
                      color: colors.grey900,
                      weight: TossFontWeight.medium,
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }
}

/// 진행 항목
class TossProgressItem {
  const TossProgressItem({
    required this.label,
    required this.value,
    this.formattedValue,
    this.color,
  });

  /// 레이블
  final String label;

  /// 값
  final double value;

  /// 포맷된 값
  final String? formattedValue;

  /// 색상
  final Color? color;
}
