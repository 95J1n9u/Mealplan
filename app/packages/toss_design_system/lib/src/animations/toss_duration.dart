/// 토스 애니메이션 지속 시간
///
/// 토스 디자인 시스템의 표준 애니메이션 지속 시간입니다.
///
/// ## 기본 사용법
/// ```dart
/// AnimatedContainer(
///   duration: TossDuration.normal,
///   curve: TossCurves.expo,
/// )
/// ```
///
/// ## 권장 가이드라인
/// - **fast (150ms)**: 마이크로 인터랙션, 버튼 상태
/// - **normal (300ms)**: 대부분의 UI 전환
/// - **slow (500ms)**: 모달, 전체 화면 전환
abstract final class TossDuration {
  TossDuration._();

  // ============================================
  // Core Durations (사용자 요구사항 기준)
  // ============================================

  /// Fast: 빠름 (150ms)
  ///
  /// 마이크로 인터랙션, 버튼 상태 변화, 작은 전환에 사용.
  /// 사용자가 변화를 인지하지만 기다림을 느끼지 않는 속도.
  static const Duration fast = Duration(milliseconds: 150);

  /// Normal: 기본 (300ms)
  ///
  /// 대부분의 UI 전환에 적합.
  /// 패널, 카드, 리스트 등의 기본 애니메이션.
  static const Duration normal = Duration(milliseconds: 300);

  /// Slow: 느림 (500ms)
  ///
  /// 모달, 바텀시트, 전체 화면 전환에 사용.
  /// 사용자가 변화를 충분히 인지할 수 있는 속도.
  static const Duration slow = Duration(milliseconds: 500);

  // ============================================
  // Extended Durations (세분화된 옵션)
  // ============================================

  /// Instant: 즉시 (0ms)
  ///
  /// 애니메이션 없이 즉시 변경.
  static const Duration instant = Duration.zero;

  /// Fastest: 가장 빠름 (50ms)
  ///
  /// 마이크로 인터랙션의 최소 단위.
  /// 리플, 호버 효과 등.
  static const Duration fastest = Duration(milliseconds: 50);

  /// Quick: 빠른 편 (100ms)
  ///
  /// 작은 요소의 빠른 피드백.
  static const Duration quick = Duration(milliseconds: 100);

  /// Medium: 중간 (200ms)
  ///
  /// fast와 normal 사이의 중간 속도.
  static const Duration medium = Duration(milliseconds: 200);

  /// Slower: 더 느림 (400ms)
  ///
  /// normal과 slow 사이의 속도.
  static const Duration slower = Duration(milliseconds: 400);

  /// Slowest: 가장 느림 (700ms)
  ///
  /// 복잡한 애니메이션, 강조가 필요한 전환.
  static const Duration slowest = Duration(milliseconds: 700);

  /// Extended: 확장 (1000ms)
  ///
  /// 특수한 경우의 긴 애니메이션.
  static const Duration extended = Duration(milliseconds: 1000);

  // ============================================
  // Semantic Durations (용도별 별칭)
  // ============================================

  /// 페이지 전환 (300ms)
  ///
  /// 화면 간 전환에 사용.
  static const Duration pageTransition = normal;

  /// 모달 전환 (400ms)
  ///
  /// 다이얼로그, 바텀시트 등장/퇴장.
  static const Duration modal = slower;

  /// 바텀시트 (400ms)
  static const Duration bottomSheet = slower;

  /// 드로어 (300ms)
  static const Duration drawer = normal;

  /// 스낵바 (200ms)
  static const Duration snackbar = medium;

  /// 리플 효과 (200ms)
  ///
  /// 버튼 리플, 터치 피드백.
  static const Duration ripple = medium;

  /// 페이드 전환 (150ms)
  ///
  /// 투명도 변화.
  static const Duration fade = fast;

  /// 스케일 전환 (150ms)
  static const Duration scale = fast;

  /// 슬라이드 전환 (300ms)
  static const Duration slide = normal;

  /// 확장 애니메이션 (250ms)
  ///
  /// 아코디언, 드롭다운 펼치기.
  static const Duration expand = Duration(milliseconds: 250);

  /// 축소 애니메이션 (200ms)
  ///
  /// 아코디언, 드롭다운 접기 (확장보다 빠름).
  static const Duration collapse = medium;

  /// 버튼 탭 (100ms)
  ///
  /// 버튼 눌림 효과.
  static const Duration buttonTap = quick;

  /// 토글 전환 (200ms)
  static const Duration toggle = medium;

  /// 탭 전환 (200ms)
  static const Duration tab = medium;

  /// 툴팁 등장 (150ms)
  static const Duration tooltip = fast;

  // ============================================
  // Repeating Animation Durations (반복 애니메이션)
  // ============================================

  /// 시머 효과 주기 (1500ms)
  ///
  /// 로딩 스켈레톤.
  static const Duration shimmer = Duration(milliseconds: 1500);

  /// 펄스 효과 주기 (1000ms)
  ///
  /// 주의 환기, 알림.
  static const Duration pulse = Duration(milliseconds: 1000);

  /// 스피너 회전 주기 (800ms)
  static const Duration spinner = Duration(milliseconds: 800);

  /// 프로그레스 애니메이션 (2000ms)
  static const Duration progress = Duration(milliseconds: 2000);

  // ============================================
  // Delay Durations (지연 시간)
  // ============================================

  /// 짧은 지연 (100ms)
  static const Duration delayShort = quick;

  /// 기본 지연 (200ms)
  static const Duration delayNormal = medium;

  /// 긴 지연 (500ms)
  static const Duration delayLong = slow;

  /// 스태거 애니메이션 간격 (50ms)
  ///
  /// 리스트 아이템 순차 등장 등.
  static const Duration staggerInterval = fastest;

  // ============================================
  // Utility Methods
  // ============================================

  /// 밀리초로 Duration 생성
  ///
  /// ```dart
  /// TossDuration.ms(250) // Duration(milliseconds: 250)
  /// ```
  static Duration ms(int milliseconds) => Duration(milliseconds: milliseconds);

  /// 초로 Duration 생성
  ///
  /// ```dart
  /// TossDuration.seconds(1.5) // Duration(milliseconds: 1500)
  /// ```
  static Duration seconds(double sec) =>
      Duration(milliseconds: (sec * 1000).round());

  /// 스태거 지연 계산
  ///
  /// 리스트 아이템 순차 등장에 사용.
  ///
  /// ```dart
  /// // 5번째 아이템의 지연 시간
  /// TossDuration.staggerDelay(4) // 200ms
  /// ```
  static Duration staggerDelay(int index, {Duration? interval}) {
    final actualInterval = interval ?? staggerInterval;
    return actualInterval * index;
  }

  // ============================================
  // Duration Information
  // ============================================

  /// 모든 기본 Duration 목록
  static const List<Duration> coreDurations = [
    instant,
    fastest,
    quick,
    fast,
    medium,
    normal,
    slower,
    slow,
    slowest,
    extended,
  ];

  /// Duration 이름 매핑
  static const Map<String, Duration> durationMap = {
    'instant': instant,
    'fastest': fastest,
    'quick': quick,
    'fast': fast,
    'medium': medium,
    'normal': normal,
    'slower': slower,
    'slow': slow,
    'slowest': slowest,
    'extended': extended,
  };

  /// 이름으로 Duration 가져오기
  static Duration? byName(String name) => durationMap[name];
}

/// Duration 확장
extension TossDurationExtension on Duration {
  /// Duration을 배수로 조정
  ///
  /// ```dart
  /// TossDuration.normal.multiply(1.5) // 450ms
  /// ```
  Duration multiply(double factor) {
    return Duration(milliseconds: (inMilliseconds * factor).round());
  }

  /// Duration을 더 빠르게 (50%)
  Duration get faster => multiply(0.5);

  /// Duration을 더 느리게 (150%)
  Duration get slower => multiply(1.5);

  /// Duration을 두 배로
  Duration get doubled => multiply(2.0);

  /// Duration을 절반으로
  Duration get halved => multiply(0.5);

  /// 초 단위로 변환
  double get inSec => inMilliseconds / 1000.0;
}
