import 'package:material_ui/material_ui.dart';

/// 토스 애니메이션 이징 곡선
///
/// 토스 디자인 시스템의 Bezier 이징 곡선입니다.
///
/// ## 기본 사용법
/// ```dart
/// AnimatedContainer(
///   curve: TossCurves.expo,
///   duration: TossDuration.normal,
/// )
/// ```
///
/// ## 원본 TDS 이징 값 (tds-easings)
/// - linear: cubic-bezier(0, 0, 1, 1)
/// - ease: cubic-bezier(0.6, 0, 0, 0.6)
/// - out: cubic-bezier(0.25, 0.1, 0.25, 1)
/// - expo: cubic-bezier(0.16, 1, 0.3, 1)
/// - back: cubic-bezier(0.34, 1.56, 0.64, 1)
abstract final class TossCurves {
  TossCurves._();

  // ============================================
  // TDS Core Bezier Curves (원본 tds-easings)
  // ============================================

  /// Linear: 일정한 속도
  /// cubic-bezier(0, 0, 1, 1)
  ///
  /// 일정한 속도로 움직이는 애니메이션.
  /// 로딩 인디케이터, 무한 회전 등에 사용.
  static const Curve linear = Curves.linear;

  /// Ease: 부드러운 시작과 끝
  /// cubic-bezier(0.6, 0, 0, 0.6)
  ///
  /// 토스 기본 이징. 자연스러운 가속/감속.
  static const Curve ease = Cubic(0.6, 0, 0, 0.6);

  /// Out: 빠르게 시작하고 부드럽게 끝
  /// cubic-bezier(0.25, 0.1, 0.25, 1)
  ///
  /// 요소가 나타날 때 사용. 빠르게 시작해서 부드럽게 멈춤.
  static const Curve out = Cubic(0.25, 0.1, 0.25, 1);

  /// Expo: 지수 곡선 (토스에서 가장 자주 사용)
  /// cubic-bezier(0.16, 1, 0.3, 1)
  ///
  /// 토스의 시그니처 이징. 매우 빠르게 시작해서 부드럽게 착지.
  /// 대부분의 UI 전환에 권장.
  static const Curve expo = Cubic(0.16, 1, 0.3, 1);

  /// Back: 약간 뒤로 갔다가 앞으로
  /// cubic-bezier(0.34, 1.56, 0.64, 1)
  ///
  /// 재미있는 오버슈트 효과. 목표를 약간 넘어섰다가 돌아옴.
  /// 버튼 클릭, 팝업 등에 사용.
  static const Curve back = Cubic(0.34, 1.56, 0.64, 1);

  // ============================================
  // Reversed Curves (역방향)
  // ============================================

  /// Ease 역방향
  static const Curve easeReversed = FlippedCurve(ease);

  /// Out 역방향
  static const Curve outReversed = FlippedCurve(out);

  /// Expo 역방향
  static const Curve expoReversed = FlippedCurve(expo);

  /// Back 역방향
  static const Curve backReversed = FlippedCurve(back);

  // ============================================
  // Standard Flutter Curves (참조용)
  // ============================================

  /// Ease In: 천천히 시작
  static const Curve easeIn = Curves.easeIn;

  /// Ease Out: 천천히 끝 (Flutter 기본 커브)
  static const Curve easeOut = Curves.easeOut;

  /// Ease In Out: 천천히 시작하고 천천히 끝
  static const Curve easeInOut = Curves.easeInOut;

  /// Fast Out Slow In: Material Design 기본 커브
  static const Curve fastOutSlowIn = Curves.fastOutSlowIn;

  /// Decelerate: 감속 커브
  static const Curve decelerate = Curves.decelerate;

  /// Bounce Out: 바운스 효과
  static const Curve bounceOut = Curves.bounceOut;

  /// Elastic Out: 탄성 효과
  static const Curve elasticOut = Curves.elasticOut;

  // ============================================
  // Semantic Aliases (용도별 별칭)
  // ============================================

  /// 요소 등장 애니메이션
  static const Curve enter = expo;

  /// 요소 퇴장 애니메이션
  static const Curve exit = ease;

  /// 페이지 전환
  static const Curve pageTransition = expo;

  /// 모달/바텀시트 등장
  static const Curve modalEnter = expo;

  /// 모달/바텀시트 퇴장
  static const Curve modalExit = ease;

  /// 버튼 탭 피드백
  static const Curve buttonTap = back;

  /// 페이드 인/아웃
  static const Curve fade = easeInOut;

  /// 스케일 변환
  static const Curve scale = expo;

  /// 슬라이드 전환
  static const Curve slide = expo;

  /// 회전
  static const Curve rotate = easeInOut;

  // ============================================
  // Interval Helpers
  // ============================================

  /// 커브에 인터벌 적용
  ///
  /// ```dart
  /// TossCurves.withInterval(TossCurves.expo, 0.0, 0.5)
  /// ```
  static Curve withInterval(Curve curve, double begin, double end) {
    return Interval(begin, end, curve: curve);
  }

  /// Expo 커브의 전반부 (0.0 ~ 0.5)
  static Curve get expoFirstHalf => const Interval(0.0, 0.5, curve: expo);

  /// Expo 커브의 후반부 (0.5 ~ 1.0)
  static Curve get expoSecondHalf => const Interval(0.5, 1.0, curve: expo);

  // ============================================
  // Custom Cubic Builder
  // ============================================

  /// 커스텀 Cubic 커브 생성
  ///
  /// ```dart
  /// final custom = TossCurves.cubic(0.2, 0.8, 0.4, 1.0);
  /// ```
  static Curve cubic(double x1, double y1, double x2, double y2) {
    return Cubic(x1, y1, x2, y2);
  }

  // ============================================
  // Curve Information
  // ============================================

  /// 모든 TDS 기본 커브 목록
  static const List<Curve> tdsCoreCurves = [
    linear,
    ease,
    out,
    expo,
    back,
  ];

  /// 커브 이름 매핑
  static const Map<String, Curve> curveMap = {
    'linear': linear,
    'ease': ease,
    'out': out,
    'expo': expo,
    'back': back,
    'easeIn': easeIn,
    'easeOut': easeOut,
    'easeInOut': easeInOut,
  };

  /// 이름으로 커브 가져오기
  static Curve? byName(String name) => curveMap[name];
}

/// Curve를 CSS cubic-bezier 문자열로 변환하는 확장
extension TossCurveExtension on Curve {
  /// Cubic 커브를 CSS cubic-bezier 문자열로 변환
  ///
  /// ```dart
  /// TossCurves.expo.toCss() // "cubic-bezier(0.16, 1, 0.3, 1)"
  /// ```
  String? toCss() {
    if (this is Cubic) {
      final cubic = this as Cubic;
      return 'cubic-bezier(${cubic.a}, ${cubic.b}, ${cubic.c}, ${cubic.d})';
    }
    return null;
  }

  /// 커브 반전
  Curve get reversed => FlippedCurve(this);
}
