import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';

/// 스테퍼 방향
enum TossStepperDirection {
  /// 가로
  horizontal,

  /// 세로
  vertical,
}

/// 스텝 상태
enum TossStepState {
  /// 대기
  pending,

  /// 진행 중
  active,

  /// 완료
  completed,

  /// 에러
  error,
}

/// 토스 스타일 스테퍼
///
/// 단계별 진행 상황을 표시하는 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossStepper(
///   currentStep: _currentStep,
///   steps: [
///     TossStep(title: '약관 동의'),
///     TossStep(title: '본인 인증'),
///     TossStep(title: '정보 입력'),
///     TossStep(title: '가입 완료'),
///   ],
/// )
/// ```
class TossStepper extends StatelessWidget {
  const TossStepper({
    super.key,
    required this.currentStep,
    required this.steps,
    this.direction = TossStepperDirection.horizontal,
    this.onStepTapped,
    this.showLabels = true,
    this.showNumbers = true,
  });

  /// 현재 단계 (0부터 시작)
  final int currentStep;

  /// 단계 목록
  final List<TossStep> steps;

  /// 방향
  final TossStepperDirection direction;

  /// 단계 탭 콜백
  final ValueChanged<int>? onStepTapped;

  /// 레이블 표시 여부
  final bool showLabels;

  /// 번호 표시 여부
  final bool showNumbers;

  @override
  Widget build(BuildContext context) {
    if (direction == TossStepperDirection.vertical) {
      return _buildVerticalStepper(context);
    }
    return _buildHorizontalStepper(context);
  }

  Widget _buildHorizontalStepper(BuildContext context) {
    final colors = context.tossColors;

    return Row(
      children: List.generate(steps.length * 2 - 1, (index) {
        if (index.isOdd) {
          // 연결선
          final stepIndex = index ~/ 2;
          final isCompleted = stepIndex < currentStep;

          return Expanded(
            child: AnimatedContainer(
              duration: TossDuration.normal,
              height: 2,
              color: isCompleted ? colors.primary : colors.grey200,
            ),
          );
        }

        final stepIndex = index ~/ 2;
        final step = steps[stepIndex];
        final state = _getStepState(stepIndex);

        return GestureDetector(
          onTap: onStepTapped != null ? () => onStepTapped!(stepIndex) : null,
          child: _buildStepIndicator(context, stepIndex, step, state),
        );
      }),
    );
  }

  Widget _buildVerticalStepper(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(steps.length * 2 - 1, (index) {
        if (index.isOdd) {
          // 연결선
          final stepIndex = index ~/ 2;
          final isCompleted = stepIndex < currentStep;

          return Padding(
            padding: const EdgeInsets.only(left: 15),
            child: AnimatedContainer(
              duration: TossDuration.normal,
              width: 2,
              height: 32,
              color: isCompleted ? colors.primary : colors.grey200,
            ),
          );
        }

        final stepIndex = index ~/ 2;
        final step = steps[stepIndex];
        final state = _getStepState(stepIndex);

        return GestureDetector(
          onTap: onStepTapped != null ? () => onStepTapped!(stepIndex) : null,
          child: Row(
            children: [
              _buildStepCircle(context, stepIndex, state),
              if (showLabels) ...[
                const SizedBox(width: TossSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        step.title,
                        style: TossTextStyle.body(
                          color: state == TossStepState.active
                              ? colors.grey900
                              : state == TossStepState.completed
                                  ? colors.grey700
                                  : colors.grey400,
                          weight: state == TossStepState.active
                              ? TossFontWeight.bold
                              : TossFontWeight.medium,
                        ),
                      ),
                      if (step.subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          step.subtitle!,
                          style: TossTextStyle.caption(color: colors.grey500),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      }),
    );
  }

  Widget _buildStepIndicator(
    BuildContext context,
    int index,
    TossStep step,
    TossStepState state,
  ) {
    final colors = context.tossColors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildStepCircle(context, index, state),
        if (showLabels) ...[
          const SizedBox(height: TossSpacing.xs),
          Text(
            step.title,
            style: TossTextStyle.caption(
              color: state == TossStepState.active
                  ? colors.primary
                  : state == TossStepState.completed
                      ? colors.grey700
                      : colors.grey400,
              weight: state == TossStepState.active
                  ? TossFontWeight.bold
                  : TossFontWeight.regular,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }

  Widget _buildStepCircle(
    BuildContext context,
    int index,
    TossStepState state,
  ) {
    final colors = context.tossColors;

    Color backgroundColor;
    Widget content;

    switch (state) {
      case TossStepState.completed:
        backgroundColor = colors.primary;
        content = const Icon(Icons.check, size: 16, color: Colors.white);
        break;
      case TossStepState.active:
        backgroundColor = colors.primary;
        content = showNumbers
            ? Text(
                '${index + 1}',
                style: TossTextStyle.caption(
                  color: Colors.white,
                  weight: TossFontWeight.bold,
                ),
              )
            : Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              );
        break;
      case TossStepState.error:
        backgroundColor = colors.red500;
        content = const Icon(Icons.close, size: 16, color: Colors.white);
        break;
      default:
        backgroundColor = colors.grey200;
        content = showNumbers
            ? Text(
                '${index + 1}',
                style: TossTextStyle.caption(
                  color: colors.grey500,
                  weight: TossFontWeight.medium,
                ),
              )
            : const SizedBox.shrink();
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
      child: Center(child: content),
    );
  }

  TossStepState _getStepState(int index) {
    final step = steps[index];
    if (step.state != null) {
      return step.state!;
    }
    if (index < currentStep) {
      return TossStepState.completed;
    }
    if (index == currentStep) {
      return TossStepState.active;
    }
    return TossStepState.pending;
  }
}

/// 스텝 정보
class TossStep {
  const TossStep({
    required this.title,
    this.subtitle,
    this.state,
    this.content,
  });

  /// 제목
  final String title;

  /// 부제목
  final String? subtitle;

  /// 상태 (null이면 자동 계산)
  final TossStepState? state;

  /// 콘텐츠 (vertical 모드에서 사용)
  final Widget? content;
}

/// 간단한 진행 표시 스테퍼
class TossProgressStepper extends StatelessWidget {
  const TossProgressStepper({
    super.key,
    required this.currentStep,
    required this.totalSteps,
    this.height = 4,
    this.showLabel = true,
  });

  /// 현재 단계
  final int currentStep;

  /// 전체 단계 수
  final int totalSteps;

  /// 높이
  final double height;

  /// 레이블 표시 여부
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final progress = currentStep / totalSteps;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showLabel) ...[
          Text(
            '$currentStep / $totalSteps',
            style: TossTextStyle.caption(
              color: colors.primary,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: TossSpacing.xs),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: Stack(
            children: [
              Container(
                height: height,
                decoration: BoxDecoration(
                  color: colors.grey200,
                ),
              ),
              AnimatedContainer(
                duration: TossDuration.normal,
                curve: TossCurves.ease,
                height: height,
                width: double.infinity,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress.clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 콘텐츠가 있는 스테퍼
class TossContentStepper extends StatelessWidget {
  const TossContentStepper({
    super.key,
    required this.currentStep,
    required this.steps,
    this.onStepContinue,
    this.onStepCancel,
    this.controlsBuilder,
  });

  /// 현재 단계
  final int currentStep;

  /// 단계 목록
  final List<TossStep> steps;

  /// 계속 버튼 콜백
  final VoidCallback? onStepContinue;

  /// 취소 버튼 콜백
  final VoidCallback? onStepCancel;

  /// 컨트롤 빌더
  final Widget Function(BuildContext, int)? controlsBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      children: List.generate(steps.length, (index) {
        final step = steps[index];
        final isActive = index == currentStep;
        final isCompleted = index < currentStep;
        final isPending = index > currentStep;

        return Column(
          children: [
            // 스텝 헤더
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 인디케이터
                Column(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: isCompleted
                            ? colors.primary
                            : isActive
                                ? colors.primary
                                : colors.grey200,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: isCompleted
                            ? const Icon(Icons.check,
                                size: 16, color: Colors.white)
                            : Text(
                                '${index + 1}',
                                style: TossTextStyle.caption(
                                  color: isActive
                                      ? Colors.white
                                      : colors.grey500,
                                  weight: TossFontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                    if (index < steps.length - 1)
                      Container(
                        width: 2,
                        height: isActive && step.content != null ? 100 : 40,
                        color: isCompleted ? colors.primary : colors.grey200,
                      ),
                  ],
                ),
                const SizedBox(width: TossSpacing.md),

                // 콘텐츠
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        step.title,
                        style: TossTextStyle.body(
                          color: isPending ? colors.grey400 : colors.grey900,
                          weight: isActive
                              ? TossFontWeight.bold
                              : TossFontWeight.medium,
                        ),
                      ),
                      if (step.subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          step.subtitle!,
                          style: TossTextStyle.caption(color: colors.grey500),
                        ),
                      ],
                      if (isActive && step.content != null) ...[
                        const SizedBox(height: TossSpacing.md),
                        step.content!,
                        if (controlsBuilder != null) ...[
                          const SizedBox(height: TossSpacing.md),
                          controlsBuilder!(context, index),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      }),
    );
  }
}
