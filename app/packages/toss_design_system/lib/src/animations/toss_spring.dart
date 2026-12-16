import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';

/// 토스 스프링 애니메이션 설정
///
/// 토스 디자인 시스템의 스프링 프리셋입니다.
/// SpringSimulation과 함께 사용합니다.
///
/// ## 기본 사용법
/// ```dart
/// // SpringSimulation 직접 사용
/// controller.animateWith(
///   SpringSimulation(TossSpring.basic, 0, 1, 0),
/// );
///
/// // Extension 사용 (권장)
/// controller.animateWithSpring(TossSpring.basic);
/// ```
///
/// ## 원본 TDS 스프링 값 (tds-spring-easing)
/// - basic: {stiffness: 200, damping: 30, mass: 1}
/// - small: {stiffness: 480, damping: 50, mass: 1}
/// - quick: {stiffness: 800, damping: 55, mass: 1}
/// - medium: {stiffness: 270, damping: 25, mass: 1}
/// - large: {stiffness: 100, damping: 15, mass: 1}
/// - slow: {stiffness: 70, damping: 20, mass: 1}
/// - rapid: {stiffness: 1000, damping: 55, mass: 1}
/// - bounce: {stiffness: 300, damping: 15, mass: 1}
abstract final class TossSpring {
  TossSpring._();

  // ============================================
  // TDS Core Spring Presets (원본 tds-spring-easing)
  // ============================================

  /// Basic: 기본 스프링 (stiffness: 200, damping: 30)
  ///
  /// 일반적인 UI 애니메이션에 적합. 토스의 기본 스프링.
  static const SpringDescription basic = SpringDescription(
    mass: 1,
    stiffness: 200,
    damping: 30,
  );

  /// Small: 작은 요소용 (stiffness: 480, damping: 50)
  ///
  /// 아이콘, 버튼 등 작은 요소에 적합.
  /// 빠르고 정확한 움직임.
  static const SpringDescription small = SpringDescription(
    mass: 1,
    stiffness: 480,
    damping: 50,
  );

  /// Quick: 빠른 응답 (stiffness: 800, damping: 55)
  ///
  /// 즉각적인 피드백이 필요할 때.
  /// 터치 응답, 토글 등에 사용.
  static const SpringDescription quick = SpringDescription(
    mass: 1,
    stiffness: 800,
    damping: 55,
  );

  /// Medium: 중간 속도 (stiffness: 270, damping: 25)
  ///
  /// 패널, 카드 등 중간 크기 요소.
  /// 약간의 오버슈트가 있는 자연스러운 움직임.
  static const SpringDescription medium = SpringDescription(
    mass: 1,
    stiffness: 270,
    damping: 25,
  );

  /// Large: 큰 요소용 (stiffness: 100, damping: 15)
  ///
  /// 전체 화면 전환, 대형 패널 등.
  /// 느리고 부드러운 움직임.
  static const SpringDescription large = SpringDescription(
    mass: 1,
    stiffness: 100,
    damping: 15,
  );

  /// Slow: 느린 애니메이션 (stiffness: 70, damping: 20)
  ///
  /// 부드럽고 우아한 전환.
  /// 강조가 필요한 UI 요소에 사용.
  static const SpringDescription slow = SpringDescription(
    mass: 1,
    stiffness: 70,
    damping: 20,
  );

  /// Rapid: 매우 빠른 반응 (stiffness: 1000, damping: 55)
  ///
  /// 터치 피드백 등 즉각적인 반응이 필요할 때.
  /// 가장 빠른 스프링.
  static const SpringDescription rapid = SpringDescription(
    mass: 1,
    stiffness: 1000,
    damping: 55,
  );

  /// Bounce: 바운스 효과 (stiffness: 300, damping: 15)
  ///
  /// 재미있는 인터랙션.
  /// 오버슈트가 크고 탄력적인 움직임.
  static const SpringDescription bounce = SpringDescription(
    mass: 1,
    stiffness: 300,
    damping: 15,
  );

  // ============================================
  // Semantic Aliases (용도별 별칭)
  // ============================================

  /// 버튼 탭 피드백
  static const SpringDescription buttonTap = quick;

  /// 카드 확장/축소
  static const SpringDescription cardExpand = medium;

  /// 모달 등장
  static const SpringDescription modalEnter = basic;

  /// 바텀시트 드래그
  static const SpringDescription bottomSheet = medium;

  /// 페이지 전환
  static const SpringDescription pageTransition = large;

  /// 리스트 아이템 등장
  static const SpringDescription listItem = small;

  /// 드래그 해제
  static const SpringDescription dragRelease = basic;

  /// 스냅 효과
  static const SpringDescription snap = quick;

  // ============================================
  // Custom Spring Builder
  // ============================================

  /// 커스텀 스프링 생성
  ///
  /// ```dart
  /// final customSpring = TossSpring.custom(
  ///   stiffness: 250,
  ///   damping: 20,
  /// );
  /// ```
  static SpringDescription custom({
    double mass = 1,
    required double stiffness,
    required double damping,
  }) {
    return SpringDescription(
      mass: mass,
      stiffness: stiffness,
      damping: damping,
    );
  }

  /// 감쇠비(damping ratio)로 스프링 생성
  ///
  /// [dampingRatio] < 1: 언더댐핑 (오버슈트)
  /// [dampingRatio] = 1: 임계 감쇠 (오버슈트 없음)
  /// [dampingRatio] > 1: 오버댐핑 (느린 수렴)
  ///
  /// ```dart
  /// final spring = TossSpring.withDampingRatio(
  ///   stiffness: 200,
  ///   ratio: 0.7, // 약간의 바운스
  /// );
  /// ```
  static SpringDescription withDampingRatio({
    double mass = 1,
    required double stiffness,
    required double ratio,
  }) {
    // 임계 감쇠: c_critical = 2 * sqrt(k * m)
    final criticalDamping = 2 * math.sqrt(stiffness * mass);
    return SpringDescription(
      mass: mass,
      stiffness: stiffness,
      damping: criticalDamping * ratio,
    );
  }

  // ============================================
  // Spring Information
  // ============================================

  /// 모든 TDS 기본 스프링 목록
  static const List<SpringDescription> tdsCoreSprings = [
    basic,
    small,
    quick,
    medium,
    large,
    slow,
    rapid,
    bounce,
  ];

  /// 스프링 이름 매핑
  static const Map<String, SpringDescription> springMap = {
    'basic': basic,
    'small': small,
    'quick': quick,
    'medium': medium,
    'large': large,
    'slow': slow,
    'rapid': rapid,
    'bounce': bounce,
  };

  /// 이름으로 스프링 가져오기
  static SpringDescription? byName(String name) => springMap[name];
}

/// 스프링 애니메이션 유틸리티 클래스
abstract final class TossSpringUtils {
  TossSpringUtils._();

  /// 스프링의 대략적인 지속 시간을 계산합니다 (초)
  ///
  /// 스프링 애니메이션은 이론적으로 무한히 지속되지만,
  /// 실제로는 특정 임계값 이하가 되면 완료로 간주합니다.
  ///
  /// ```dart
  /// final duration = TossSpringUtils.estimateDuration(TossSpring.basic);
  /// print('약 ${duration}초'); // 약 0.5초
  /// ```
  static double estimateDuration(
    SpringDescription spring, {
    double tolerance = 0.001,
  }) {
    // 감쇠 고유 주파수와 감쇠비 계산
    final omega0 = math.sqrt(spring.stiffness / spring.mass);
    final zeta = spring.damping / (2 * math.sqrt(spring.stiffness * spring.mass));

    // 언더댐핑의 경우 (zeta < 1)
    if (zeta < 1) {
      // 진폭이 tolerance 이하로 떨어지는 시간 추정
      // A * e^(-zeta * omega0 * t) = tolerance
      // t = -ln(tolerance / A) / (zeta * omega0)
      final settlingTime = -math.log(tolerance) / (zeta * omega0);
      return settlingTime;
    }

    // 임계 감쇠 또는 오버댐핑
    return 4 / (zeta * omega0);
  }

  /// 스프링의 지속 시간을 Duration으로 반환
  static Duration estimateDurationAsDuration(
    SpringDescription spring, {
    double tolerance = 0.001,
  }) {
    final seconds = estimateDuration(spring, tolerance: tolerance);
    return Duration(milliseconds: (seconds * 1000).round());
  }

  /// SpringSimulation 생성 헬퍼
  static SpringSimulation createSimulation(
    SpringDescription spring, {
    double start = 0,
    double end = 1,
    double velocity = 0,
  }) {
    return SpringSimulation(spring, start, end, velocity);
  }

  /// 스프링이 오버슈트(바운스)하는지 확인
  ///
  /// 감쇠비가 1 미만이면 언더댐핑 상태로 오버슈트가 발생합니다.
  static bool willOvershoot(SpringDescription spring) {
    final criticalDamping = 2 * math.sqrt(spring.stiffness * spring.mass);
    return spring.damping < criticalDamping;
  }

  /// 감쇠비 계산
  static double getDampingRatio(SpringDescription spring) {
    final criticalDamping = 2 * math.sqrt(spring.stiffness * spring.mass);
    return spring.damping / criticalDamping;
  }
}

/// AnimationController 확장 - 스프링 애니메이션
extension TossSpringAnimationExtension on AnimationController {
  /// 스프링 애니메이션으로 forward
  ///
  /// ```dart
  /// controller.animateWithSpring(TossSpring.basic);
  /// controller.animateWithSpring(TossSpring.bounce, velocity: 2.0);
  /// ```
  TickerFuture animateWithSpring(
    SpringDescription spring, {
    double? from,
    double velocity = 0,
  }) {
    if (from != null) {
      value = from;
    }
    final simulation = SpringSimulation(spring, value, 1.0, velocity);
    return animateWith(simulation);
  }

  /// 스프링 애니메이션으로 특정 값까지 이동
  ///
  /// ```dart
  /// controller.animateToWithSpring(0.5, TossSpring.medium);
  /// ```
  TickerFuture animateToWithSpring(
    double target,
    SpringDescription spring, {
    double velocity = 0,
  }) {
    final simulation = SpringSimulation(spring, value, target, velocity);
    return animateWith(simulation);
  }

  /// 스프링 애니메이션으로 reverse
  ///
  /// ```dart
  /// controller.reverseWithSpring(TossSpring.basic);
  /// ```
  TickerFuture reverseWithSpring(
    SpringDescription spring, {
    double? from,
    double velocity = 0,
  }) {
    if (from != null) {
      value = from;
    }
    final simulation = SpringSimulation(spring, value, 0.0, velocity);
    return animateWith(simulation);
  }

  /// 플링(fling) 스타일 스프링 애니메이션
  ///
  /// 현재 속도를 사용하여 자연스러운 감속을 구현합니다.
  /// 스크롤, 드래그 해제 등에 사용.
  ///
  /// ```dart
  /// // 드래그 속도에 따라 애니메이션
  /// controller.flingWithSpring(
  ///   TossSpring.basic,
  ///   velocity: details.primaryVelocity! / 1000,
  /// );
  /// ```
  TickerFuture flingWithSpring(
    SpringDescription spring, {
    required double velocity,
    double? target,
  }) {
    // 속도 방향에 따라 타겟 결정
    final actualTarget = target ?? (velocity >= 0 ? 1.0 : 0.0);
    final simulation = SpringSimulation(spring, value, actualTarget, velocity);
    return animateWith(simulation);
  }
}

/// 스프링 기반 Curve 클래스
///
/// SpringDescription을 Curve로 사용할 수 있게 해주는 클래스.
/// ImplicitlyAnimatedWidget 등에서 스프링 효과를 사용할 때 유용합니다.
///
/// ```dart
/// AnimatedContainer(
///   curve: TossSpringCurve(TossSpring.basic),
///   duration: TossSpringUtils.estimateDurationAsDuration(TossSpring.basic),
///   // ...
/// )
/// ```
class TossSpringCurve extends Curve {
  /// TossSpringCurve 생성자
  TossSpringCurve(this.spring) {
    _simulation = SpringSimulation(spring, 0.0, 1.0, 0.0);
    _duration = TossSpringUtils.estimateDuration(spring);
  }

  /// 스프링 설명
  final SpringDescription spring;

  /// 시뮬레이션 캐시
  late final SpringSimulation _simulation;

  /// 추정 지속 시간
  late final double _duration;

  @override
  double transformInternal(double t) {
    // t를 실제 시뮬레이션 시간으로 변환
    final simulationTime = t * _duration;
    return _simulation.x(simulationTime).clamp(0.0, 1.0);
  }

  @override
  String toString() {
    return 'TossSpringCurve(stiffness: ${spring.stiffness}, damping: ${spring.damping})';
  }
}

/// SpringDescription 확장
extension TossSpringDescriptionExtension on SpringDescription {
  /// Curve로 변환
  ///
  /// ```dart
  /// final curve = TossSpring.basic.asCurve;
  /// ```
  TossSpringCurve get asCurve => TossSpringCurve(this);

  /// SpringSimulation 생성
  SpringSimulation toSimulation({
    double start = 0,
    double end = 1,
    double velocity = 0,
  }) {
    return SpringSimulation(this, start, end, velocity);
  }

  /// 예상 지속 시간 (Duration)
  Duration get estimatedDuration =>
      TossSpringUtils.estimateDurationAsDuration(this);

  /// 오버슈트 여부
  bool get willOvershoot => TossSpringUtils.willOvershoot(this);

  /// 감쇠비
  double get dampingRatio => TossSpringUtils.getDampingRatio(this);
}
