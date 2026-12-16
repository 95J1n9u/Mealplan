import 'package:material_ui/material_ui.dart';
import 'toss_colors.dart';
import 'toss_adaptive_colors.dart';

/// ColorScheme에 토스 색상을 추가하는 확장
///
/// Material ColorScheme에서 토스 색상에 쉽게 접근할 수 있습니다.
///
/// ```dart
/// // ColorScheme에서 직접 접근
/// Theme.of(context).colorScheme.tossBlue500
///
/// // 또는
/// context.colorScheme.tossBackground
/// ```
extension TossColorSchemeExtension on ColorScheme {
  // ============================================
  // Toss Primary Colors
  // ============================================

  /// 토스 프라이머리 색상 (Blue 500)
  Color get tossPrimary => TossColors.blue500;

  /// 토스 세컨더리 색상 (Grey 700)
  Color get tossSecondary => TossColors.grey700;

  // ============================================
  // Toss Background Colors
  // ============================================

  /// 토스 배경색
  Color get tossBackground =>
      brightness == Brightness.dark ? TossColors.darkBackground : TossColors.lightBackground;

  /// 토스 레이어드 배경색
  Color get tossLayeredBackground => brightness == Brightness.dark
      ? TossColors.darkLayeredBackground
      : TossColors.lightLayeredBackground;

  /// 토스 플로팅 배경색
  Color get tossFloatBackground => brightness == Brightness.dark
      ? TossColors.darkFloatBackground
      : TossColors.lightFloatBackground;

  /// 토스 회색 배경색
  Color get tossGreyBackground => brightness == Brightness.dark
      ? TossColors.darkGreyBackground
      : TossColors.lightGreyBackground;

  /// 토스 헤어라인 테두리
  Color get tossHairlineBorder => brightness == Brightness.dark
      ? TossColors.darkHairlineBorder
      : TossColors.lightHairlineBorder;

  /// 토스 딤드 배경색
  Color get tossDimmedBackground => brightness == Brightness.dark
      ? TossColors.darkDimmedBackground
      : TossColors.lightDimmedBackground;

  // ============================================
  // Toss Adaptive Colors
  // ============================================

  /// 토스 적응형 색상 객체
  TossAdaptiveColors get tossColors =>
      brightness == Brightness.dark ? TossAdaptiveColors.dark : TossAdaptiveColors.light;

  // ============================================
  // Toss Blue
  // ============================================

  Color get tossBlue50 =>
      brightness == Brightness.dark ? TossColors.darkBlue50 : TossColors.blue50;
  Color get tossBlue100 =>
      brightness == Brightness.dark ? TossColors.darkBlue100 : TossColors.blue100;
  Color get tossBlue200 =>
      brightness == Brightness.dark ? TossColors.darkBlue200 : TossColors.blue200;
  Color get tossBlue300 =>
      brightness == Brightness.dark ? TossColors.darkBlue300 : TossColors.blue300;
  Color get tossBlue400 =>
      brightness == Brightness.dark ? TossColors.darkBlue400 : TossColors.blue400;
  Color get tossBlue500 =>
      brightness == Brightness.dark ? TossColors.darkBlue500 : TossColors.blue500;
  Color get tossBlue600 =>
      brightness == Brightness.dark ? TossColors.darkBlue600 : TossColors.blue600;
  Color get tossBlue700 =>
      brightness == Brightness.dark ? TossColors.darkBlue700 : TossColors.blue700;
  Color get tossBlue800 =>
      brightness == Brightness.dark ? TossColors.darkBlue800 : TossColors.blue800;
  Color get tossBlue900 =>
      brightness == Brightness.dark ? TossColors.darkBlue900 : TossColors.blue900;

  // ============================================
  // Toss Grey
  // ============================================

  Color get tossGrey50 =>
      brightness == Brightness.dark ? TossColors.darkGrey50 : TossColors.grey50;
  Color get tossGrey100 =>
      brightness == Brightness.dark ? TossColors.darkGrey100 : TossColors.grey100;
  Color get tossGrey200 =>
      brightness == Brightness.dark ? TossColors.darkGrey200 : TossColors.grey200;
  Color get tossGrey300 =>
      brightness == Brightness.dark ? TossColors.darkGrey300 : TossColors.grey300;
  Color get tossGrey400 =>
      brightness == Brightness.dark ? TossColors.darkGrey400 : TossColors.grey400;
  Color get tossGrey500 =>
      brightness == Brightness.dark ? TossColors.darkGrey500 : TossColors.grey500;
  Color get tossGrey600 =>
      brightness == Brightness.dark ? TossColors.darkGrey600 : TossColors.grey600;
  Color get tossGrey700 =>
      brightness == Brightness.dark ? TossColors.darkGrey700 : TossColors.grey700;
  Color get tossGrey800 =>
      brightness == Brightness.dark ? TossColors.darkGrey800 : TossColors.grey800;
  Color get tossGrey900 =>
      brightness == Brightness.dark ? TossColors.darkGrey900 : TossColors.grey900;

  // ============================================
  // Toss Red
  // ============================================

  Color get tossRed50 =>
      brightness == Brightness.dark ? TossColors.darkRed50 : TossColors.red50;
  Color get tossRed100 =>
      brightness == Brightness.dark ? TossColors.darkRed100 : TossColors.red100;
  Color get tossRed200 =>
      brightness == Brightness.dark ? TossColors.darkRed200 : TossColors.red200;
  Color get tossRed300 =>
      brightness == Brightness.dark ? TossColors.darkRed300 : TossColors.red300;
  Color get tossRed400 =>
      brightness == Brightness.dark ? TossColors.darkRed400 : TossColors.red400;
  Color get tossRed500 =>
      brightness == Brightness.dark ? TossColors.darkRed500 : TossColors.red500;
  Color get tossRed600 =>
      brightness == Brightness.dark ? TossColors.darkRed600 : TossColors.red600;
  Color get tossRed700 =>
      brightness == Brightness.dark ? TossColors.darkRed700 : TossColors.red700;
  Color get tossRed800 =>
      brightness == Brightness.dark ? TossColors.darkRed800 : TossColors.red800;
  Color get tossRed900 =>
      brightness == Brightness.dark ? TossColors.darkRed900 : TossColors.red900;

  // ============================================
  // Toss Green
  // ============================================

  Color get tossGreen50 =>
      brightness == Brightness.dark ? TossColors.darkGreen50 : TossColors.green50;
  Color get tossGreen100 =>
      brightness == Brightness.dark ? TossColors.darkGreen100 : TossColors.green100;
  Color get tossGreen200 =>
      brightness == Brightness.dark ? TossColors.darkGreen200 : TossColors.green200;
  Color get tossGreen300 =>
      brightness == Brightness.dark ? TossColors.darkGreen300 : TossColors.green300;
  Color get tossGreen400 =>
      brightness == Brightness.dark ? TossColors.darkGreen400 : TossColors.green400;
  Color get tossGreen500 =>
      brightness == Brightness.dark ? TossColors.darkGreen500 : TossColors.green500;
  Color get tossGreen600 =>
      brightness == Brightness.dark ? TossColors.darkGreen600 : TossColors.green600;
  Color get tossGreen700 =>
      brightness == Brightness.dark ? TossColors.darkGreen700 : TossColors.green700;
  Color get tossGreen800 =>
      brightness == Brightness.dark ? TossColors.darkGreen800 : TossColors.green800;
  Color get tossGreen900 =>
      brightness == Brightness.dark ? TossColors.darkGreen900 : TossColors.green900;

  // ============================================
  // Toss Orange
  // ============================================

  Color get tossOrange50 =>
      brightness == Brightness.dark ? TossColors.darkOrange50 : TossColors.orange50;
  Color get tossOrange500 =>
      brightness == Brightness.dark ? TossColors.darkOrange500 : TossColors.orange500;

  // ============================================
  // Toss Yellow
  // ============================================

  Color get tossYellow50 =>
      brightness == Brightness.dark ? TossColors.darkYellow50 : TossColors.yellow50;
  Color get tossYellow500 =>
      brightness == Brightness.dark ? TossColors.darkYellow500 : TossColors.yellow500;

  // ============================================
  // Toss Teal
  // ============================================

  Color get tossTeal50 =>
      brightness == Brightness.dark ? TossColors.darkTeal50 : TossColors.teal50;
  Color get tossTeal500 =>
      brightness == Brightness.dark ? TossColors.darkTeal500 : TossColors.teal500;

  // ============================================
  // Toss Purple
  // ============================================

  Color get tossPurple50 =>
      brightness == Brightness.dark ? TossColors.darkPurple50 : TossColors.purple50;
  Color get tossPurple500 =>
      brightness == Brightness.dark ? TossColors.darkPurple500 : TossColors.purple500;

  // ============================================
  // Semantic Colors
  // ============================================

  /// 성공 색상
  Color get tossSuccess => tossGreen500;

  /// 경고 색상
  Color get tossWarning => tossYellow500;

  /// 정보 색상
  Color get tossInfo => tossTeal500;

  /// 에러 색상
  Color get tossDanger => tossRed500;

  // ============================================
  // Text Colors
  // ============================================

  /// 기본 텍스트 색상
  Color get tossTextPrimary => tossGrey900;

  /// 보조 텍스트 색상
  Color get tossTextSecondary => tossGrey700;

  /// 3차 텍스트 색상
  Color get tossTextTertiary => tossGrey600;

  /// 비활성 텍스트 색상
  Color get tossTextDisabled => tossGrey400;

  /// 플레이스홀더 색상
  Color get tossPlaceholder => tossGrey500;
}

/// BuildContext에서 ColorScheme에 쉽게 접근하는 확장
extension TossColorSchemeContextExtension on BuildContext {
  /// 현재 테마의 ColorScheme
  ColorScheme get colorScheme => Theme.of(this).colorScheme;
}
