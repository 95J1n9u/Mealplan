import 'package:material_ui/material_ui.dart';
import '../colors/toss_adaptive_colors.dart';
import '../colors/toss_colors.dart';
import 'toss_theme_extension.dart';

/// BuildContext 확장
///
/// context에서 바로 토스 테마 값에 접근할 수 있습니다.
///
/// ## 색상 접근
/// ```dart
/// Container(color: context.tossColors.background)
/// Container(color: context.tossColors.blue500)
/// ```
///
/// ## 텍스트 스타일 접근
/// ```dart
/// Text('제목', style: context.tossTextStyles.t1())
/// Text('본문', style: context.tossTextStyles.body(color: context.tossColors.grey700))
/// ```
///
/// ## 테마 확인
/// ```dart
/// if (context.isDarkMode) {
///   // 다크 모드 전용 로직
/// }
/// ```
extension TossContextExtension on BuildContext {
  // ============================================
  // Theme Extension Access
  // ============================================

  /// 토스 테마 확장 객체
  TossThemeExtension? get _tossTheme =>
      Theme.of(this).extension<TossThemeExtension>();

  /// 현재 테마의 토스 적응형 색상
  ///
  /// ```dart
  /// Container(color: context.tossColors.blue500)
  /// Container(color: context.tossColors.background)
  /// ```
  TossAdaptiveColors get tossColors {
    final extension = _tossTheme;
    if (extension != null) {
      return extension.colors;
    }
    // Fallback: brightness 기반으로 색상 반환
    return Theme.of(this).brightness == Brightness.dark
        ? TossAdaptiveColors.dark
        : TossAdaptiveColors.light;
  }

  /// 현재 테마의 토스 텍스트 스타일
  ///
  /// ```dart
  /// Text('안녕', style: context.tossTextStyles.t1())
  /// Text('본문', style: context.tossTextStyles.body())
  /// ```
  TossTextStyles get tossTextStyles {
    final extension = _tossTheme;
    if (extension != null) {
      return extension.textStyles;
    }
    // Fallback: brightness 기반으로 생성
    return TossTextStyles.fromBrightness(Theme.of(this).brightness);
  }

  /// 토스 테마 전체 접근
  ///
  /// ```dart
  /// final toss = context.toss;
  /// Container(color: toss.colors.blue500)
  /// Text('안녕', style: toss.textStyles.t1())
  /// ```
  TossThemeExtension get toss {
    final extension = _tossTheme;
    if (extension != null) {
      return extension;
    }
    // Fallback
    return Theme.of(this).brightness == Brightness.dark
        ? TossThemeExtension.dark
        : TossThemeExtension.light;
  }

  // ============================================
  // Static Colors Access
  // ============================================

  /// 토스 정적 색상 클래스 (테마 무관)
  ///
  /// 테마에 상관없이 고정된 색상이 필요할 때 사용.
  /// ```dart
  /// Container(color: TossColors.blue500)
  /// ```
  Type get staticColors => TossColors;

  // ============================================
  // Theme Mode Detection
  // ============================================

  /// 현재 테마가 다크 모드인지 확인
  ///
  /// ```dart
  /// if (context.isDarkMode) {
  ///   // 다크 모드 전용 로직
  /// }
  /// ```
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;

  /// 현재 테마가 라이트 모드인지 확인
  bool get isLightMode => Theme.of(this).brightness == Brightness.light;

  /// 현재 테마의 밝기
  Brightness get brightness => Theme.of(this).brightness;

  // ============================================
  // Material Theme Access
  // ============================================

  /// 현재 테마의 ThemeData
  ThemeData get theme => Theme.of(this);

  /// 현재 테마의 ColorScheme
  ColorScheme get colorScheme => Theme.of(this).colorScheme;

  /// 현재 테마의 TextTheme
  TextTheme get textTheme => Theme.of(this).textTheme;

  // ============================================
  // Media Query Shortcuts
  // ============================================

  /// 화면 크기
  Size get screenSize => MediaQuery.sizeOf(this);

  /// 화면 너비
  double get screenWidth => MediaQuery.sizeOf(this).width;

  /// 화면 높이
  double get screenHeight => MediaQuery.sizeOf(this).height;

  /// 화면 padding (safe area)
  EdgeInsets get screenPadding => MediaQuery.paddingOf(this);

  /// 상단 safe area 높이
  double get topSafeArea => MediaQuery.paddingOf(this).top;

  /// 하단 safe area 높이
  double get bottomSafeArea => MediaQuery.paddingOf(this).bottom;

  /// 좌측 safe area 너비
  double get leftSafeArea => MediaQuery.paddingOf(this).left;

  /// 우측 safe area 너비
  double get rightSafeArea => MediaQuery.paddingOf(this).right;

  /// 텍스트 스케일 팩터
  double get textScaleFactor => MediaQuery.textScalerOf(this).scale(1);

  /// 텍스트 스케일러
  TextScaler get textScaler => MediaQuery.textScalerOf(this);

  /// 디바이스 픽셀 비율
  double get devicePixelRatio => MediaQuery.devicePixelRatioOf(this);

  /// 플랫폼 밝기 (시스템 설정)
  Brightness get platformBrightness => MediaQuery.platformBrightnessOf(this);

  // ============================================
  // Responsive Helpers
  // ============================================

  /// 모바일 화면 여부 (너비 < 600)
  bool get isMobile => screenWidth < 600;

  /// 태블릿 화면 여부 (600 <= 너비 < 1200)
  bool get isTablet => screenWidth >= 600 && screenWidth < 1200;

  /// 데스크톱 화면 여부 (너비 >= 1200)
  bool get isDesktop => screenWidth >= 1200;

  /// 가로 모드 여부
  bool get isLandscape => screenWidth > screenHeight;

  /// 세로 모드 여부
  bool get isPortrait => screenHeight >= screenWidth;
}
