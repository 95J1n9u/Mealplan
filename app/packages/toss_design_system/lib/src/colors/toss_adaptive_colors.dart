import 'package:material_ui/material_ui.dart';
import 'toss_colors.dart';
import 'toss_primary_palette.dart';

/// 테마에 따라 자동 전환되는 적응형 색상
///
/// Light/Dark 테마에 따라 적절한 색상을 반환합니다.
/// 커스텀 프라이머리 색상을 지원하여 브랜드 색상으로 변경 가능합니다.
///
/// ```dart
/// // context에서 직접 사용
/// Container(color: context.tossColors.background)
///
/// // primary 색상 사용 (커스텀 가능)
/// Container(color: context.tossColors.primary)
///
/// // 또는 명시적으로
/// final colors = TossAdaptiveColors.of(context);
/// Container(color: colors.primary)
/// ```
class TossAdaptiveColors {
  const TossAdaptiveColors._({
    // Primary (customizable)
    required this.primary50,
    required this.primary100,
    required this.primary200,
    required this.primary300,
    required this.primary400,
    required this.primary500,
    required this.primary600,
    required this.primary700,
    required this.primary800,
    required this.primary900,
    // Background
    required this.background,
    required this.layeredBackground,
    required this.floatBackground,
    required this.dimmedBackground,
    required this.backgroundDimmed,
    required this.hairlineBorder,
    required this.greyBackground,
    required this.pcScreenBg,
    required this.backgroundLevel01,
    required this.backgroundLevel02,
    required this.backgroundLevelB01,
    // Disabled
    required this.disabledPrimary,
    // Grey
    required this.grey50,
    required this.grey100,
    required this.grey200,
    required this.grey300,
    required this.grey400,
    required this.grey500,
    required this.grey600,
    required this.grey700,
    required this.grey800,
    required this.grey900,
    // Grey Opacity
    required this.greyOpacity50,
    required this.greyOpacity100,
    required this.greyOpacity200,
    required this.greyOpacity300,
    required this.greyOpacity400,
    required this.greyOpacity500,
    required this.greyOpacity600,
    required this.greyOpacity700,
    required this.greyOpacity800,
    required this.greyOpacity900,
    // Blue (static, for when blue is specifically needed)
    required this.blue50,
    required this.blue100,
    required this.blue200,
    required this.blue300,
    required this.blue400,
    required this.blue500,
    required this.blue600,
    required this.blue700,
    required this.blue800,
    required this.blue900,
    // Red
    required this.red50,
    required this.red100,
    required this.red200,
    required this.red300,
    required this.red400,
    required this.red500,
    required this.red600,
    required this.red700,
    required this.red800,
    required this.red900,
    // Orange
    required this.orange50,
    required this.orange100,
    required this.orange200,
    required this.orange300,
    required this.orange400,
    required this.orange500,
    required this.orange600,
    required this.orange700,
    required this.orange800,
    required this.orange900,
    // Yellow
    required this.yellow50,
    required this.yellow100,
    required this.yellow200,
    required this.yellow300,
    required this.yellow400,
    required this.yellow500,
    required this.yellow600,
    required this.yellow700,
    required this.yellow800,
    required this.yellow900,
    // Green
    required this.green50,
    required this.green100,
    required this.green200,
    required this.green300,
    required this.green400,
    required this.green500,
    required this.green600,
    required this.green700,
    required this.green800,
    required this.green900,
    // Teal
    required this.teal50,
    required this.teal100,
    required this.teal200,
    required this.teal300,
    required this.teal400,
    required this.teal500,
    required this.teal600,
    required this.teal700,
    required this.teal800,
    required this.teal900,
    // Purple
    required this.purple50,
    required this.purple100,
    required this.purple200,
    required this.purple300,
    required this.purple400,
    required this.purple500,
    required this.purple600,
    required this.purple700,
    required this.purple800,
    required this.purple900,
  });

  // ============================================
  // Primary Colors (Customizable)
  // ============================================

  /// Primary 50 - 가장 밝은 프라이머리 (배경용)
  final Color primary50;

  /// Primary 100 - disabled 배경
  final Color primary100;

  /// Primary 200 - weak 버튼 배경
  final Color primary200;

  /// Primary 300
  final Color primary300;

  /// Primary 400
  final Color primary400;

  /// Primary 500 - 메인 프라이머리 색상
  final Color primary500;

  /// Primary 600 - pressed 상태
  final Color primary600;

  /// Primary 700
  final Color primary700;

  /// Primary 800
  final Color primary800;

  /// Primary 900 - 가장 어두운 프라이머리
  final Color primary900;

  // ============================================
  // Background Colors
  // ============================================

  /// 기본 배경색
  final Color background;

  /// 레이어드 배경색 (카드, 시트 등)
  final Color layeredBackground;

  /// 플로팅 배경색 (팝업, 모달 등)
  final Color floatBackground;

  /// 딤드 배경색 (오버레이)
  final Color dimmedBackground;

  /// 딤드 배경색 (오버레이) - alias
  final Color backgroundDimmed;

  /// 헤어라인 테두리 색상
  final Color hairlineBorder;

  /// 회색 배경색
  final Color greyBackground;

  /// PC 화면 배경색
  final Color pcScreenBg;

  /// 배경 레벨 01
  final Color backgroundLevel01;

  /// 배경 레벨 02
  final Color backgroundLevel02;

  /// 배경 레벨 B01
  final Color backgroundLevelB01;

  // ============================================
  // Disabled Colors
  // ============================================

  /// 비활성화된 Primary (primary100 사용)
  final Color disabledPrimary;

  // ============================================
  // Grey Scale
  // ============================================

  final Color grey50;
  final Color grey100;
  final Color grey200;
  final Color grey300;
  final Color grey400;
  final Color grey500;
  final Color grey600;
  final Color grey700;
  final Color grey800;
  final Color grey900;

  // ============================================
  // Grey Opacity
  // ============================================

  final Color greyOpacity50;
  final Color greyOpacity100;
  final Color greyOpacity200;
  final Color greyOpacity300;
  final Color greyOpacity400;
  final Color greyOpacity500;
  final Color greyOpacity600;
  final Color greyOpacity700;
  final Color greyOpacity800;
  final Color greyOpacity900;

  // ============================================
  // Blue (Static - 고정 블루가 필요할 때)
  // ============================================

  final Color blue50;
  final Color blue100;
  final Color blue200;
  final Color blue300;
  final Color blue400;
  final Color blue500;
  final Color blue600;
  final Color blue700;
  final Color blue800;
  final Color blue900;

  // ============================================
  // Red
  // ============================================

  final Color red50;
  final Color red100;
  final Color red200;
  final Color red300;
  final Color red400;
  final Color red500;
  final Color red600;
  final Color red700;
  final Color red800;
  final Color red900;

  // ============================================
  // Orange
  // ============================================

  final Color orange50;
  final Color orange100;
  final Color orange200;
  final Color orange300;
  final Color orange400;
  final Color orange500;
  final Color orange600;
  final Color orange700;
  final Color orange800;
  final Color orange900;

  // ============================================
  // Yellow
  // ============================================

  final Color yellow50;
  final Color yellow100;
  final Color yellow200;
  final Color yellow300;
  final Color yellow400;
  final Color yellow500;
  final Color yellow600;
  final Color yellow700;
  final Color yellow800;
  final Color yellow900;

  // ============================================
  // Green
  // ============================================

  final Color green50;
  final Color green100;
  final Color green200;
  final Color green300;
  final Color green400;
  final Color green500;
  final Color green600;
  final Color green700;
  final Color green800;
  final Color green900;

  // ============================================
  // Teal
  // ============================================

  final Color teal50;
  final Color teal100;
  final Color teal200;
  final Color teal300;
  final Color teal400;
  final Color teal500;
  final Color teal600;
  final Color teal700;
  final Color teal800;
  final Color teal900;

  // ============================================
  // Purple
  // ============================================

  final Color purple50;
  final Color purple100;
  final Color purple200;
  final Color purple300;
  final Color purple400;
  final Color purple500;
  final Color purple600;
  final Color purple700;
  final Color purple800;
  final Color purple900;

  // ============================================
  // Convenience Getters
  // ============================================

  /// Primary 색상 (커스텀 가능)
  Color get primary => primary500;

  /// 에러 색상 (Red 500)
  Color get error => red500;

  /// 성공 색상 (Green 500)
  Color get success => green500;

  /// 경고 색상 (Yellow 500)
  Color get warning => yellow500;

  /// 정보 색상 (Teal 500)
  Color get info => teal500;

  /// 텍스트 기본 색상
  Color get textPrimary => grey900;

  /// 텍스트 보조 색상
  Color get textSecondary => grey700;

  /// 텍스트 3차 색상
  Color get textTertiary => grey600;

  /// 텍스트 비활성 색상
  Color get textDisabled => grey400;

  /// 플레이스홀더 색상
  Color get placeholder => grey500;

  /// 테두리 기본 색상
  Color get border => grey200;

  /// 테두리 포커스 색상 (Primary 사용)
  Color get borderFocused => primary500;

  /// 테두리 에러 색상
  Color get borderError => red500;

  // ============================================
  // Light Theme Factory
  // ============================================

  /// Light 테마용 색상 생성
  ///
  /// [primaryColor]를 지정하면 해당 색상으로 primary 팔레트가 생성됩니다.
  /// 지정하지 않으면 기본 토스 블루가 사용됩니다.
  ///
  /// ```dart
  /// // 기본 토스 블루
  /// TossAdaptiveColors.createLight()
  ///
  /// // 커스텀 그린
  /// TossAdaptiveColors.createLight(primaryColor: Color(0xFF10B981))
  /// ```
  static TossAdaptiveColors createLight({Color? primaryColor}) {
    final palette = primaryColor != null
        ? TossPrimaryPalette(primaryColor)
        : TossPrimaryPalette.tossBlue;

    return TossAdaptiveColors._(
      // Primary (from palette)
      primary50: palette.shade50,
      primary100: palette.shade100,
      primary200: palette.shade200,
      primary300: palette.shade300,
      primary400: palette.shade400,
      primary500: palette.shade500,
      primary600: palette.shade600,
      primary700: palette.shade700,
      primary800: palette.shade800,
      primary900: palette.shade900,
      // Background (Toss style: grey bg, white cards, grey sub-elements)
      background: const Color(0xFFF3F4F6),
      layeredBackground: const Color(0xFFFFFFFF),
      floatBackground: const Color(0xFFF3F4F6),
      dimmedBackground: const Color(0x33000000), // rgba(0,0,0,0.2)
      backgroundDimmed: const Color(0x33000000),
      hairlineBorder: const Color(0xFFE5E8EB),
      greyBackground: const Color(0xFFF2F4F6),
      pcScreenBg: const Color(0xFFF6F7F9),
      backgroundLevel01: const Color(0xFFFFFFFF),
      backgroundLevel02: const Color(0xFFFFFFFF),
      backgroundLevelB01: const Color(0xFFF2F4F6),
      // Disabled
      disabledPrimary: palette.shade100,
      // Grey (Light)
      grey50: TossColors.grey50,
      grey100: TossColors.grey100,
      grey200: TossColors.grey200,
      grey300: TossColors.grey300,
      grey400: TossColors.grey400,
      grey500: TossColors.grey500,
      grey600: TossColors.grey600,
      grey700: TossColors.grey700,
      grey800: TossColors.grey800,
      grey900: TossColors.grey900,
      // Grey Opacity (Light) - rgba values from CSS
      greyOpacity50: const Color(0x05001733),
      greyOpacity100: const Color(0x0D022047),
      greyOpacity200: const Color(0x1A001B37),
      greyOpacity300: const Color(0x2E001D3A),
      greyOpacity400: const Color(0x4F001936),
      greyOpacity500: const Color(0x75031832),
      greyOpacity600: const Color(0x9400132B),
      greyOpacity700: const Color(0xB3031228),
      greyOpacity800: const Color(0xCC000C1E),
      greyOpacity900: const Color(0xE8020913),
      // Blue (Light) - 고정
      blue50: TossColors.blue50,
      blue100: TossColors.blue100,
      blue200: TossColors.blue200,
      blue300: TossColors.blue300,
      blue400: TossColors.blue400,
      blue500: TossColors.blue500,
      blue600: TossColors.blue600,
      blue700: TossColors.blue700,
      blue800: TossColors.blue800,
      blue900: TossColors.blue900,
      // Red (Light)
      red50: TossColors.red50,
      red100: TossColors.red100,
      red200: TossColors.red200,
      red300: TossColors.red300,
      red400: TossColors.red400,
      red500: TossColors.red500,
      red600: TossColors.red600,
      red700: TossColors.red700,
      red800: TossColors.red800,
      red900: TossColors.red900,
      // Orange (Light)
      orange50: TossColors.orange50,
      orange100: TossColors.orange100,
      orange200: TossColors.orange200,
      orange300: TossColors.orange300,
      orange400: TossColors.orange400,
      orange500: TossColors.orange500,
      orange600: TossColors.orange600,
      orange700: TossColors.orange700,
      orange800: TossColors.orange800,
      orange900: TossColors.orange900,
      // Yellow (Light)
      yellow50: TossColors.yellow50,
      yellow100: TossColors.yellow100,
      yellow200: TossColors.yellow200,
      yellow300: TossColors.yellow300,
      yellow400: TossColors.yellow400,
      yellow500: TossColors.yellow500,
      yellow600: TossColors.yellow600,
      yellow700: TossColors.yellow700,
      yellow800: TossColors.yellow800,
      yellow900: TossColors.yellow900,
      // Green (Light)
      green50: TossColors.green50,
      green100: TossColors.green100,
      green200: TossColors.green200,
      green300: TossColors.green300,
      green400: TossColors.green400,
      green500: TossColors.green500,
      green600: TossColors.green600,
      green700: TossColors.green700,
      green800: TossColors.green800,
      green900: TossColors.green900,
      // Teal (Light)
      teal50: TossColors.teal50,
      teal100: TossColors.teal100,
      teal200: TossColors.teal200,
      teal300: TossColors.teal300,
      teal400: TossColors.teal400,
      teal500: TossColors.teal500,
      teal600: TossColors.teal600,
      teal700: TossColors.teal700,
      teal800: TossColors.teal800,
      teal900: TossColors.teal900,
      // Purple (Light)
      purple50: TossColors.purple50,
      purple100: TossColors.purple100,
      purple200: TossColors.purple200,
      purple300: TossColors.purple300,
      purple400: TossColors.purple400,
      purple500: TossColors.purple500,
      purple600: TossColors.purple600,
      purple700: TossColors.purple700,
      purple800: TossColors.purple800,
      purple900: TossColors.purple900,
    );
  }

  // ============================================
  // Dark Theme Factory
  // ============================================

  /// Dark 테마용 색상 생성
  ///
  /// [primaryColor]를 지정하면 해당 색상으로 primary 팔레트가 생성됩니다.
  /// 지정하지 않으면 기본 토스 블루가 사용됩니다.
  ///
  /// ```dart
  /// // 기본 토스 블루
  /// TossAdaptiveColors.createDark()
  ///
  /// // 커스텀 그린
  /// TossAdaptiveColors.createDark(primaryColor: Color(0xFF10B981))
  /// ```
  static TossAdaptiveColors createDark({Color? primaryColor}) {
    final palette = primaryColor != null
        ? TossPrimaryPalette(primaryColor)
        : TossPrimaryPalette.tossBlue;

    return TossAdaptiveColors._(
      // Primary (from palette - dark variants)
      primary50: palette.darkShade50,
      primary100: palette.darkShade100,
      primary200: palette.darkShade200,
      primary300: palette.darkShade300,
      primary400: palette.darkShade400,
      primary500: palette.darkShade500,
      primary600: palette.darkShade600,
      primary700: palette.darkShade700,
      primary800: palette.darkShade800,
      primary900: palette.darkShade900,
      // Background (Toss dark: deep black bg, dark cards, darker sub-elements)
      background: const Color(0xFF101012),
      layeredBackground: const Color(0xFF18171C),
      floatBackground: const Color(0xFF2C2C34),
      dimmedBackground: const Color(0x8F000000), // rgba(0,0,0,0.56)
      backgroundDimmed: const Color(0x8F000000),
      hairlineBorder: const Color(0xFF3C3C47),
      greyBackground: const Color(0xFF101013),
      pcScreenBg: const Color(0xFF202027),
      backgroundLevel01: const Color(0xFF202027),
      backgroundLevel02: const Color(0xFF2C2C35),
      backgroundLevelB01: const Color(0xFF101013),
      // Disabled
      disabledPrimary: palette.darkShade100,
      // Grey (Dark - inverted scale)
      grey50: TossColors.darkGrey50,
      grey100: TossColors.darkGrey100,
      grey200: TossColors.darkGrey200,
      grey300: TossColors.darkGrey300,
      grey400: TossColors.darkGrey400,
      grey500: TossColors.darkGrey500,
      grey600: TossColors.darkGrey600,
      grey700: TossColors.darkGrey700,
      grey800: TossColors.darkGrey800,
      grey900: TossColors.darkGrey900,
      // Grey Opacity (Dark) - rgba values from CSS
      greyOpacity50: const Color(0x0DD1D1FD),
      greyOpacity100: const Color(0x1CD9D9FF),
      greyOpacity200: const Color(0x30DEDEFF),
      greyOpacity300: const Color(0x45E0E0FF),
      greyOpacity400: const Color(0x5CE8E8FD),
      greyOpacity500: const Color(0x78F2F2FF),
      greyOpacity600: const Color(0x99F8F8FF),
      greyOpacity700: const Color(0xBFFDFDFF),
      greyOpacity800: const Color(0xE3FDFDFE),
      greyOpacity900: const Color(0xFFFFFFFF),
      // Blue (Dark)
      blue50: TossColors.darkBlue50,
      blue100: TossColors.darkBlue100,
      blue200: TossColors.darkBlue200,
      blue300: TossColors.darkBlue300,
      blue400: TossColors.darkBlue400,
      blue500: TossColors.darkBlue500,
      blue600: TossColors.darkBlue600,
      blue700: TossColors.darkBlue700,
      blue800: TossColors.darkBlue800,
      blue900: TossColors.darkBlue900,
      // Red (Dark)
      red50: TossColors.darkRed50,
      red100: TossColors.darkRed100,
      red200: TossColors.darkRed200,
      red300: TossColors.darkRed300,
      red400: TossColors.darkRed400,
      red500: TossColors.darkRed500,
      red600: TossColors.darkRed600,
      red700: TossColors.darkRed700,
      red800: TossColors.darkRed800,
      red900: TossColors.darkRed900,
      // Orange (Dark)
      orange50: TossColors.darkOrange50,
      orange100: TossColors.darkOrange100,
      orange200: TossColors.darkOrange200,
      orange300: TossColors.darkOrange300,
      orange400: TossColors.darkOrange400,
      orange500: TossColors.darkOrange500,
      orange600: TossColors.darkOrange600,
      orange700: TossColors.darkOrange700,
      orange800: TossColors.darkOrange800,
      orange900: TossColors.darkOrange900,
      // Yellow (Dark)
      yellow50: TossColors.darkYellow50,
      yellow100: TossColors.darkYellow100,
      yellow200: TossColors.darkYellow200,
      yellow300: TossColors.darkYellow300,
      yellow400: TossColors.darkYellow400,
      yellow500: TossColors.darkYellow500,
      yellow600: TossColors.darkYellow600,
      yellow700: TossColors.darkYellow700,
      yellow800: TossColors.darkYellow800,
      yellow900: TossColors.darkYellow900,
      // Green (Dark)
      green50: TossColors.darkGreen50,
      green100: TossColors.darkGreen100,
      green200: TossColors.darkGreen200,
      green300: TossColors.darkGreen300,
      green400: TossColors.darkGreen400,
      green500: TossColors.darkGreen500,
      green600: TossColors.darkGreen600,
      green700: TossColors.darkGreen700,
      green800: TossColors.darkGreen800,
      green900: TossColors.darkGreen900,
      // Teal (Dark)
      teal50: TossColors.darkTeal50,
      teal100: TossColors.darkTeal100,
      teal200: TossColors.darkTeal200,
      teal300: TossColors.darkTeal300,
      teal400: TossColors.darkTeal400,
      teal500: TossColors.darkTeal500,
      teal600: TossColors.darkTeal600,
      teal700: TossColors.darkTeal700,
      teal800: TossColors.darkTeal800,
      teal900: TossColors.darkTeal900,
      // Purple (Dark)
      purple50: TossColors.darkPurple50,
      purple100: TossColors.darkPurple100,
      purple200: TossColors.darkPurple200,
      purple300: TossColors.darkPurple300,
      purple400: TossColors.darkPurple400,
      purple500: TossColors.darkPurple500,
      purple600: TossColors.darkPurple600,
      purple700: TossColors.darkPurple700,
      purple800: TossColors.darkPurple800,
      purple900: TossColors.darkPurple900,
    );
  }

  // ============================================
  // Static Instances (Default Toss Blue)
  // ============================================

  /// Light 테마용 기본 색상 (토스 블루)
  static final TossAdaptiveColors light = createLight();

  /// Dark 테마용 기본 색상 (토스 블루)
  static final TossAdaptiveColors dark = createDark();

  // ============================================
  // Factory Methods
  // ============================================

  /// 현재 테마에 맞는 색상을 반환합니다.
  ///
  /// ```dart
  /// final colors = TossAdaptiveColors.of(context);
  /// Container(color: colors.background)
  /// ```
  static TossAdaptiveColors of(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return brightness == Brightness.dark ? dark : light;
  }

  /// Brightness에 맞는 색상을 반환합니다.
  static TossAdaptiveColors fromBrightness(Brightness brightness) {
    return brightness == Brightness.dark ? dark : light;
  }

  /// 다크 모드 여부에 맞는 색상을 반환합니다.
  static TossAdaptiveColors fromDarkMode(bool isDarkMode) {
    return isDarkMode ? dark : light;
  }

  // ============================================
  // Legacy Support (deprecated)
  // ============================================

  /// @deprecated Use disabledPrimary instead
  Color get disabledBlue500 => disabledPrimary;
}
