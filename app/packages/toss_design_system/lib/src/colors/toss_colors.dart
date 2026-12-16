import 'package:material_ui/material_ui.dart';

/// 토스 브랜드 색상 팔레트
///
/// 토스 디자인 시스템의 정적 색상을 제공합니다.
/// 모든 색상은 50~900 단계로 구성되어 있으며, 500이 기본 색상입니다.
///
/// ```dart
/// // 정적 색상 사용
/// Container(color: TossColors.blue500)
///
/// // 브랜드 프라이머리 색상
/// Container(color: TossColors.primary)
/// ```
abstract final class TossColors {
  TossColors._();

  // ============================================
  // Brand Colors
  // ============================================

  /// 토스 브랜드 프라이머리 색상 (Blue 500)
  static const Color primary = blue500;

  /// 토스 브랜드 세컨더리 색상 (Grey 700)
  static const Color secondary = grey700;

  // ============================================
  // Grey Scale (Light Theme Base)
  // ============================================

  /// Grey 50 - 가장 밝은 회색 (#F9FAFB)
  static const Color grey50 = Color(0xFFF9FAFB);

  /// Grey 100 - 매우 밝은 회색 (#F2F4F6)
  static const Color grey100 = Color(0xFFF2F4F6);

  /// Grey 200 - 밝은 회색 (#E5E8EB)
  static const Color grey200 = Color(0xFFE5E8EB);

  /// Grey 300 - 연한 회색 (#D1D6DB)
  static const Color grey300 = Color(0xFFD1D6DB);

  /// Grey 400 - 중간 밝은 회색 (#B0B8C1)
  static const Color grey400 = Color(0xFFB0B8C1);

  /// Grey 500 - 기본 회색 (#8B95A1)
  static const Color grey500 = Color(0xFF8B95A1);

  /// Grey 600 - 중간 어두운 회색 (#6B7684)
  static const Color grey600 = Color(0xFF6B7684);

  /// Grey 700 - 어두운 회색 (#4E5968)
  static const Color grey700 = Color(0xFF4E5968);

  /// Grey 800 - 매우 어두운 회색 (#333D4B)
  static const Color grey800 = Color(0xFF333D4B);

  /// Grey 900 - 가장 어두운 회색 (#191F28)
  static const Color grey900 = Color(0xFF191F28);

  // ============================================
  // Blue (Primary Color)
  // ============================================

  /// Blue 50 - 가장 밝은 파랑 (#E8F3FF)
  static const Color blue50 = Color(0xFFE8F3FF);

  /// Blue 100 (#C9E2FF)
  static const Color blue100 = Color(0xFFC9E2FF);

  /// Blue 200 (#90C2FF)
  static const Color blue200 = Color(0xFF90C2FF);

  /// Blue 300 (#64A8FF)
  static const Color blue300 = Color(0xFF64A8FF);

  /// Blue 400 (#4593FC)
  static const Color blue400 = Color(0xFF4593FC);

  /// Blue 500 - 토스 시그니처 블루 (#3182F6)
  static const Color blue500 = Color(0xFF3182F6);

  /// Blue 600 (#2272EB)
  static const Color blue600 = Color(0xFF2272EB);

  /// Blue 700 (#1B64DA)
  static const Color blue700 = Color(0xFF1B64DA);

  /// Blue 800 (#1957C2)
  static const Color blue800 = Color(0xFF1957C2);

  /// Blue 900 - 가장 어두운 파랑 (#194AA6)
  static const Color blue900 = Color(0xFF194AA6);

  // ============================================
  // Red (Error/Danger)
  // ============================================

  /// Red 50 (#FFEEEE)
  static const Color red50 = Color(0xFFFFEEEE);

  /// Red 100 (#FFD4D6)
  static const Color red100 = Color(0xFFFFD4D6);

  /// Red 200 (#FEAFB4)
  static const Color red200 = Color(0xFFFEAFB4);

  /// Red 300 (#FB8890)
  static const Color red300 = Color(0xFFFB8890);

  /// Red 400 (#F66570)
  static const Color red400 = Color(0xFFF66570);

  /// Red 500 - 에러/위험 색상 (#F04452)
  static const Color red500 = Color(0xFFF04452);

  /// Red 600 (#E42939)
  static const Color red600 = Color(0xFFE42939);

  /// Red 700 (#D22030)
  static const Color red700 = Color(0xFFD22030);

  /// Red 800 (#BC1B2A)
  static const Color red800 = Color(0xFFBC1B2A);

  /// Red 900 (#A51926)
  static const Color red900 = Color(0xFFA51926);

  // ============================================
  // Orange
  // ============================================

  /// Orange 50 (#FFF3E0)
  static const Color orange50 = Color(0xFFFFF3E0);

  /// Orange 100 (#FFE0B0)
  static const Color orange100 = Color(0xFFFFE0B0);

  /// Orange 200 (#FFCD80)
  static const Color orange200 = Color(0xFFFFCD80);

  /// Orange 300 (#FFBD51)
  static const Color orange300 = Color(0xFFFFBD51);

  /// Orange 400 (#FFA927)
  static const Color orange400 = Color(0xFFFFA927);

  /// Orange 500 (#FE9800)
  static const Color orange500 = Color(0xFFFE9800);

  /// Orange 600 (#FB8800)
  static const Color orange600 = Color(0xFFFB8800);

  /// Orange 700 (#F57800)
  static const Color orange700 = Color(0xFFF57800);

  /// Orange 800 (#ED6700)
  static const Color orange800 = Color(0xFFED6700);

  /// Orange 900 (#E45600)
  static const Color orange900 = Color(0xFFE45600);

  // ============================================
  // Yellow
  // ============================================

  /// Yellow 50 (#FFF9E7)
  static const Color yellow50 = Color(0xFFFFF9E7);

  /// Yellow 100 (#FFEFBF)
  static const Color yellow100 = Color(0xFFFFEFBF);

  /// Yellow 200 (#FFE69B)
  static const Color yellow200 = Color(0xFFFFE69B);

  /// Yellow 300 (#FFDD78)
  static const Color yellow300 = Color(0xFFFFDD78);

  /// Yellow 400 (#FFD158)
  static const Color yellow400 = Color(0xFFFFD158);

  /// Yellow 500 (#FFC342)
  static const Color yellow500 = Color(0xFFFFC342);

  /// Yellow 600 (#FFB331)
  static const Color yellow600 = Color(0xFFFFB331);

  /// Yellow 700 (#FAA131)
  static const Color yellow700 = Color(0xFFFAA131);

  /// Yellow 800 (#EE8F11)
  static const Color yellow800 = Color(0xFFEE8F11);

  /// Yellow 900 (#DD7D02)
  static const Color yellow900 = Color(0xFFDD7D02);

  // ============================================
  // Green (Success)
  // ============================================

  /// Green 50 (#F0FAF6)
  static const Color green50 = Color(0xFFF0FAF6);

  /// Green 100 (#AEEFD5)
  static const Color green100 = Color(0xFFAEEFD5);

  /// Green 200 (#76E4B8)
  static const Color green200 = Color(0xFF76E4B8);

  /// Green 300 (#3FD599)
  static const Color green300 = Color(0xFF3FD599);

  /// Green 400 (#15C47E)
  static const Color green400 = Color(0xFF15C47E);

  /// Green 500 - 성공 색상 (#03B26C)
  static const Color green500 = Color(0xFF03B26C);

  /// Green 600 (#02A262)
  static const Color green600 = Color(0xFF02A262);

  /// Green 700 (#029359)
  static const Color green700 = Color(0xFF029359);

  /// Green 800 (#028450)
  static const Color green800 = Color(0xFF028450);

  /// Green 900 (#027648)
  static const Color green900 = Color(0xFF027648);

  // ============================================
  // Teal
  // ============================================

  /// Teal 50 (#EDF8F8)
  static const Color teal50 = Color(0xFFEDF8F8);

  /// Teal 100 (#BCE9E9)
  static const Color teal100 = Color(0xFFBCE9E9);

  /// Teal 200 (#89D8D8)
  static const Color teal200 = Color(0xFF89D8D8);

  /// Teal 300 (#58C7C7)
  static const Color teal300 = Color(0xFF58C7C7);

  /// Teal 400 (#30B6B6)
  static const Color teal400 = Color(0xFF30B6B6);

  /// Teal 500 (#18A5A5)
  static const Color teal500 = Color(0xFF18A5A5);

  /// Teal 600 (#109595)
  static const Color teal600 = Color(0xFF109595);

  /// Teal 700 (#0C8585)
  static const Color teal700 = Color(0xFF0C8585);

  /// Teal 800 (#097575)
  static const Color teal800 = Color(0xFF097575);

  /// Teal 900 (#076565)
  static const Color teal900 = Color(0xFF076565);

  // ============================================
  // Purple
  // ============================================

  /// Purple 50 (#F9F0FC)
  static const Color purple50 = Color(0xFFF9F0FC);

  /// Purple 100 (#EDCCF8)
  static const Color purple100 = Color(0xFFEDCCF8);

  /// Purple 200 (#DA9BEF)
  static const Color purple200 = Color(0xFFDA9BEF);

  /// Purple 300 (#C770E4)
  static const Color purple300 = Color(0xFFC770E4);

  /// Purple 400 (#B44BD7)
  static const Color purple400 = Color(0xFFB44BD7);

  /// Purple 500 (#A234C7)
  static const Color purple500 = Color(0xFFA234C7);

  /// Purple 600 (#9128B4)
  static const Color purple600 = Color(0xFF9128B4);

  /// Purple 700 (#8222A2)
  static const Color purple700 = Color(0xFF8222A2);

  /// Purple 800 (#73228E)
  static const Color purple800 = Color(0xFF73228E);

  /// Purple 900 (#65237B)
  static const Color purple900 = Color(0xFF65237B);

  // ============================================
  // Grey Opacity (Light Theme - Dark text on light bg)
  // ============================================

  /// Grey Opacity 50 - rgba(0,23,51,0.02)
  static Color get greyOpacity50 =>
      const Color(0xFF001733).withValues(alpha: 0.02);

  /// Grey Opacity 100 - rgba(2,32,71,0.05)
  static Color get greyOpacity100 =>
      const Color(0xFF022047).withValues(alpha: 0.05);

  /// Grey Opacity 200 - rgba(0,27,55,0.1)
  static Color get greyOpacity200 =>
      const Color(0xFF001B37).withValues(alpha: 0.10);

  /// Grey Opacity 300 - rgba(0,29,58,0.18)
  static Color get greyOpacity300 =>
      const Color(0xFF001D3A).withValues(alpha: 0.18);

  /// Grey Opacity 400 - rgba(0,25,54,0.31)
  static Color get greyOpacity400 =>
      const Color(0xFF001936).withValues(alpha: 0.31);

  /// Grey Opacity 500 - rgba(3,24,50,0.46)
  static Color get greyOpacity500 =>
      const Color(0xFF031832).withValues(alpha: 0.46);

  /// Grey Opacity 600 - rgba(0,19,43,0.58)
  static Color get greyOpacity600 =>
      const Color(0xFF00132B).withValues(alpha: 0.58);

  /// Grey Opacity 700 - rgba(3,18,40,0.7)
  static Color get greyOpacity700 =>
      const Color(0xFF031228).withValues(alpha: 0.70);

  /// Grey Opacity 800 - rgba(0,12,30,0.8)
  static Color get greyOpacity800 =>
      const Color(0xFF000C1E).withValues(alpha: 0.80);

  /// Grey Opacity 900 - rgba(2,9,19,0.91)
  static Color get greyOpacity900 =>
      const Color(0xFF020913).withValues(alpha: 0.91);

  // ============================================
  // White Opacity (Dark Theme - Light text on dark bg)
  // ============================================

  /// White Opacity 50 - rgba(209,209,253,0.05)
  static Color get whiteOpacity50 =>
      const Color(0xFFD1D1FD).withValues(alpha: 0.05);

  /// White Opacity 100 - rgba(217,217,255,0.11)
  static Color get whiteOpacity100 =>
      const Color(0xFFD9D9FF).withValues(alpha: 0.11);

  /// White Opacity 200 - rgba(222,222,255,0.19)
  static Color get whiteOpacity200 =>
      const Color(0xFFDEDEFF).withValues(alpha: 0.19);

  /// White Opacity 300 - rgba(224,224,255,0.27)
  static Color get whiteOpacity300 =>
      const Color(0xFFE0E0FF).withValues(alpha: 0.27);

  /// White Opacity 400 - rgba(232,232,253,0.36)
  static Color get whiteOpacity400 =>
      const Color(0xFFE8E8FD).withValues(alpha: 0.36);

  /// White Opacity 500 - rgba(242,242,255,0.47)
  static Color get whiteOpacity500 =>
      const Color(0xFFF2F2FF).withValues(alpha: 0.47);

  /// White Opacity 600 - rgba(248,248,255,0.6)
  static Color get whiteOpacity600 =>
      const Color(0xFFF8F8FF).withValues(alpha: 0.60);

  /// White Opacity 700 - rgba(253,253,255,0.75)
  static Color get whiteOpacity700 =>
      const Color(0xFFFDFDFF).withValues(alpha: 0.75);

  /// White Opacity 800 - rgba(253,253,254,0.89)
  static Color get whiteOpacity800 =>
      const Color(0xFFFDFDFE).withValues(alpha: 0.89);

  /// White Opacity 900
  static const Color whiteOpacity900 = white;

  // ============================================
  // Basic Colors
  // ============================================

  /// 순수 흰색 (#FFFFFF)
  static const Color white = Color(0xFFFFFFFF);

  /// 순수 검정색 (#000000)
  static const Color black = Color(0xFF000000);

  /// 투명
  static const Color transparent = Color(0x00000000);

  // ============================================
  // Dark Theme Grey Scale (Inverse)
  // ============================================

  /// Dark Grey 50 (#202027)
  static const Color darkGrey50 = Color(0xFF202027);

  /// Dark Grey 100 (#2C2C35)
  static const Color darkGrey100 = Color(0xFF2C2C35);

  /// Dark Grey 200 (#3C3C47)
  static const Color darkGrey200 = Color(0xFF3C3C47);

  /// Dark Grey 300 (#4D4D59)
  static const Color darkGrey300 = Color(0xFF4D4D59);

  /// Dark Grey 400 (#62626D)
  static const Color darkGrey400 = Color(0xFF62626D);

  /// Dark Grey 500 (#7E7E87)
  static const Color darkGrey500 = Color(0xFF7E7E87);

  /// Dark Grey 600 (#9E9EA4)
  static const Color darkGrey600 = Color(0xFF9E9EA4);

  /// Dark Grey 700 (#C3C3C6)
  static const Color darkGrey700 = Color(0xFFC3C3C6);

  /// Dark Grey 800 (#E4E4E5)
  static const Color darkGrey800 = Color(0xFFE4E4E5);

  /// Dark Grey 900 (#FFFFFF)
  static const Color darkGrey900 = Color(0xFFFFFFFF);

  // ============================================
  // Dark Theme Blue
  // ============================================

  /// Dark Blue 50 (#202C4D)
  static const Color darkBlue50 = Color(0xFF202C4D);

  /// Dark Blue 100 (#23386A)
  static const Color darkBlue100 = Color(0xFF23386A);

  /// Dark Blue 200 (#25478C)
  static const Color darkBlue200 = Color(0xFF25478C);

  /// Dark Blue 300 (#265AB3)
  static const Color darkBlue300 = Color(0xFF265AB3);

  /// Dark Blue 400 (#2970D9)
  static const Color darkBlue400 = Color(0xFF2970D9);

  /// Dark Blue 500 (#3485FA)
  static const Color darkBlue500 = Color(0xFF3485FA);

  /// Dark Blue 600 (#449BFF)
  static const Color darkBlue600 = Color(0xFF449BFF);

  /// Dark Blue 700 (#61B0FF)
  static const Color darkBlue700 = Color(0xFF61B0FF);

  /// Dark Blue 800 (#8FCDFF)
  static const Color darkBlue800 = Color(0xFF8FCDFF);

  /// Dark Blue 900 (#C8E7FF)
  static const Color darkBlue900 = Color(0xFFC8E7FF);

  // ============================================
  // Dark Theme Red
  // ============================================

  /// Dark Red 50 (#3C2020)
  static const Color darkRed50 = Color(0xFF3C2020);

  /// Dark Red 100 (#562025)
  static const Color darkRed100 = Color(0xFF562025);

  /// Dark Red 200 (#7A242D)
  static const Color darkRed200 = Color(0xFF7A242D);

  /// Dark Red 300 (#9E2733)
  static const Color darkRed300 = Color(0xFF9E2733);

  /// Dark Red 400 (#CA2F3D)
  static const Color darkRed400 = Color(0xFFCA2F3D);

  /// Dark Red 500 (#F04251)
  static const Color darkRed500 = Color(0xFFF04251);

  /// Dark Red 600 (#FA616D)
  static const Color darkRed600 = Color(0xFFFA616D);

  /// Dark Red 700 (#FE818B)
  static const Color darkRed700 = Color(0xFFFE818B);

  /// Dark Red 800 (#FFA8AD)
  static const Color darkRed800 = Color(0xFFFFA8AD);

  /// Dark Red 900 (#FFD1D3)
  static const Color darkRed900 = Color(0xFFFFD1D3);

  // ============================================
  // Dark Theme Green
  // ============================================

  /// Dark Green 50 (#153729)
  static const Color darkGreen50 = Color(0xFF153729);

  /// Dark Green 100 (#135338)
  static const Color darkGreen100 = Color(0xFF135338);

  /// Dark Green 200 (#136D47)
  static const Color darkGreen200 = Color(0xFF136D47);

  /// Dark Green 300 (#138A59)
  static const Color darkGreen300 = Color(0xFF138A59);

  /// Dark Green 400 (#13A065)
  static const Color darkGreen400 = Color(0xFF13A065);

  /// Dark Green 500 (#16BB76)
  static const Color darkGreen500 = Color(0xFF16BB76);

  /// Dark Green 600 (#26CF88)
  static const Color darkGreen600 = Color(0xFF26CF88);

  /// Dark Green 700 (#4EE4A6)
  static const Color darkGreen700 = Color(0xFF4EE4A6);

  /// Dark Green 800 (#82F6C5)
  static const Color darkGreen800 = Color(0xFF82F6C5);

  /// Dark Green 900 (#CCFFEA)
  static const Color darkGreen900 = Color(0xFFCCFFEA);

  // ============================================
  // Dark Theme Orange
  // ============================================

  /// Dark Orange 50 (#3D2500)
  static const Color darkOrange50 = Color(0xFF3D2500);

  /// Dark Orange 100 (#563200)
  static const Color darkOrange100 = Color(0xFF563200);

  /// Dark Orange 200 (#804600)
  static const Color darkOrange200 = Color(0xFF804600);

  /// Dark Orange 300 (#A85F00)
  static const Color darkOrange300 = Color(0xFFA85F00);

  /// Dark Orange 400 (#CF7200)
  static const Color darkOrange400 = Color(0xFFCF7200);

  /// Dark Orange 500 (#F18600)
  static const Color darkOrange500 = Color(0xFFF18600);

  /// Dark Orange 600 (#FD9528)
  static const Color darkOrange600 = Color(0xFFFD9528);

  /// Dark Orange 700 (#FFA861)
  static const Color darkOrange700 = Color(0xFFFFA861);

  /// Dark Orange 800 (#FFC39E)
  static const Color darkOrange800 = Color(0xFFFFC39E);

  /// Dark Orange 900 (#FFE4D6)
  static const Color darkOrange900 = Color(0xFFFFE4D6);

  // ============================================
  // Dark Theme Yellow
  // ============================================

  /// Dark Yellow 50 (#3D2D1A)
  static const Color darkYellow50 = Color(0xFF3D2D1A);

  /// Dark Yellow 100 (#724C1E)
  static const Color darkYellow100 = Color(0xFF724C1E);

  /// Dark Yellow 200 (#B56F1D)
  static const Color darkYellow200 = Color(0xFFB56F1D);

  /// Dark Yellow 300 (#EB8B1E)
  static const Color darkYellow300 = Color(0xFFEB8B1E);

  /// Dark Yellow 400 (#FFA126)
  static const Color darkYellow400 = Color(0xFFFFA126);

  /// Dark Yellow 500 (#FFB134)
  static const Color darkYellow500 = Color(0xFFFFB134);

  /// Dark Yellow 600 (#FFC259)
  static const Color darkYellow600 = Color(0xFFFFC259);

  /// Dark Yellow 700 (#FFD68A)
  static const Color darkYellow700 = Color(0xFFFFD68A);

  /// Dark Yellow 800 (#FFE5B2)
  static const Color darkYellow800 = Color(0xFFFFE5B2);

  /// Dark Yellow 900 (#FFF1D4)
  static const Color darkYellow900 = Color(0xFFFFF1D4);

  // ============================================
  // Dark Theme Teal
  // ============================================

  /// Dark Teal 50 (#203537)
  static const Color darkTeal50 = Color(0xFF203537);

  /// Dark Teal 100 (#224E51)
  static const Color darkTeal100 = Color(0xFF224E51);

  /// Dark Teal 200 (#226368)
  static const Color darkTeal200 = Color(0xFF226368);

  /// Dark Teal 300 (#247E85)
  static const Color darkTeal300 = Color(0xFF247E85);

  /// Dark Teal 400 (#26939A)
  static const Color darkTeal400 = Color(0xFF26939A);

  /// Dark Teal 500 (#2EAAB2)
  static const Color darkTeal500 = Color(0xFF2EAAB2);

  /// Dark Teal 600 (#43BEC7)
  static const Color darkTeal600 = Color(0xFF43BEC7);

  /// Dark Teal 700 (#65D4DC)
  static const Color darkTeal700 = Color(0xFF65D4DC);

  /// Dark Teal 800 (#9BE8EE)
  static const Color darkTeal800 = Color(0xFF9BE8EE);

  /// Dark Teal 900 (#D6FCFF)
  static const Color darkTeal900 = Color(0xFFD6FCFF);

  // ============================================
  // Dark Theme Purple
  // ============================================

  /// Dark Purple 50 (#3F2447)
  static const Color darkPurple50 = Color(0xFF3F2447);

  /// Dark Purple 100 (#522361)
  static const Color darkPurple100 = Color(0xFF522361);

  /// Dark Purple 200 (#66247B)
  static const Color darkPurple200 = Color(0xFF66247B);

  /// Dark Purple 300 (#7B2595)
  static const Color darkPurple300 = Color(0xFF7B2595);

  /// Dark Purple 400 (#962FB5)
  static const Color darkPurple400 = Color(0xFF962FB5);

  /// Dark Purple 500 (#AE3DD1)
  static const Color darkPurple500 = Color(0xFFAE3DD1);

  /// Dark Purple 600 (#C353E5)
  static const Color darkPurple600 = Color(0xFFC353E5);

  /// Dark Purple 700 (#D77CF2)
  static const Color darkPurple700 = Color(0xFFD77CF2);

  /// Dark Purple 800 (#EAACFC)
  static const Color darkPurple800 = Color(0xFFEAACFC);

  /// Dark Purple 900 (#F6D9FF)
  static const Color darkPurple900 = Color(0xFFF6D9FF);

  // ============================================
  // Background Colors (Light Theme)
  // ============================================

  /// Light Theme 배경색 (#FFFFFF)
  static const Color lightBackground = Color(0xFFFFFFFF);

  /// Light Theme 레이어드 배경색 (#FFFFFF)
  static const Color lightLayeredBackground = Color(0xFFFFFFFF);

  /// Light Theme 플로팅 배경색 (#FFFFFF)
  static const Color lightFloatBackground = Color(0xFFFFFFFF);

  /// Light Theme 딤드 배경색 (20% opacity)
  static Color get lightDimmedBackground => black.withValues(alpha: 0.2);

  /// Light Theme 헤어라인 테두리 (#E5E8EB)
  static const Color lightHairlineBorder = Color(0xFFE5E8EB);

  /// Light Theme 회색 배경 (#F2F4F6)
  static const Color lightGreyBackground = Color(0xFFF2F4F6);

  /// Light Theme PC 화면 배경 (#F6F7F9)
  static const Color lightPcScreenBg = Color(0xFFF6F7F9);

  // ============================================
  // Background Colors (Dark Theme)
  // ============================================

  /// Dark Theme 배경색 (#17171C)
  static const Color darkBackground = Color(0xFF17171C);

  /// Dark Theme 레이어드 배경색 (#202027)
  static const Color darkLayeredBackground = Color(0xFF202027);

  /// Dark Theme 플로팅 배경색 (#2C2C35)
  static const Color darkFloatBackground = Color(0xFF2C2C35);

  /// Dark Theme 딤드 배경색 (56% opacity)
  static Color get darkDimmedBackground => black.withValues(alpha: 0.56);

  /// Dark Theme 헤어라인 테두리 (#3C3C47)
  static const Color darkHairlineBorder = Color(0xFF3C3C47);

  /// Dark Theme 회색 배경 (#101013)
  static const Color darkGreyBackground = Color(0xFF101013);

  /// Dark Theme PC 화면 배경 (#202027)
  static const Color darkPcScreenBg = Color(0xFF202027);

  // ============================================
  // Utility Methods
  // ============================================

  /// 색상 리스트 반환 (디버깅/프리뷰용)
  static List<Color> get greyScale => [
        grey50,
        grey100,
        grey200,
        grey300,
        grey400,
        grey500,
        grey600,
        grey700,
        grey800,
        grey900,
      ];

  /// 블루 색상 리스트
  static List<Color> get blueScale => [
        blue50,
        blue100,
        blue200,
        blue300,
        blue400,
        blue500,
        blue600,
        blue700,
        blue800,
        blue900,
      ];

  /// 레드 색상 리스트
  static List<Color> get redScale => [
        red50,
        red100,
        red200,
        red300,
        red400,
        red500,
        red600,
        red700,
        red800,
        red900,
      ];

  /// 그린 색상 리스트
  static List<Color> get greenScale => [
        green50,
        green100,
        green200,
        green300,
        green400,
        green500,
        green600,
        green700,
        green800,
        green900,
      ];
}
