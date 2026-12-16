import 'package:material_ui/material_ui.dart';
import 'toss_font_weight.dart';

/// 토스 타이포그래피 스타일
///
/// 토스 디자인 시스템의 타이포그래피 규칙을 따릅니다.
/// - t1~t7: 제목 스타일 (Title)
/// - st1~st13: 부제목/본문 스타일 (Subtitle)
///
/// ## 기본 사용법
/// ```dart
/// Text('제목', style: TossTextStyle.t1())
/// Text('본문', style: TossTextStyle.st9(color: TossColors.grey700))
/// ```
///
/// ## 접근성 스케일 적용
/// ```dart
/// // MediaQuery의 textScaleFactor를 자동으로 적용
/// Text('접근성 지원', style: TossTextStyle.t1().withAccessibility(context))
///
/// // 또는 빌더 메서드 사용
/// TossTextStyle.t1(context: context) // 자동으로 접근성 스케일 적용
/// ```
///
/// ## 타이포그래피 규칙 순서 (원본 TDS 기준)
/// t1(30) → st1(29) → st2(28) → st3(27) → t2(26) → st4(25) → st5(24) → st6(23)
/// → t3(22) → st7(21) → t4(20) → st8(19) → st9(18) → t5(17) → st10(16) → t6(15)
/// → st11(14) → t7(13) → st12(12) → st13(11)
abstract final class TossTextStyle {
  TossTextStyle._();

  /// 기본 폰트 패밀리
  /// Pretendard 폰트가 설치되어 있지 않으면 시스템 폰트 사용
  static const String fontFamily = 'Pretendard';

  /// 폰트 패밀리 폴백 리스트
  static const List<String> fontFamilyFallback = [
    '-apple-system',
    'BlinkMacSystemFont',
    'Segoe UI',
    'Roboto',
    'Helvetica Neue',
    'Arial',
    'sans-serif',
  ];

  /// 기본 letterSpacing
  static const double defaultLetterSpacing = -0.3;

  // ============================================
  // Text Size Map (원본 TDS textSizeMap 기준)
  // fontSize → lineHeight 매핑
  // ============================================

  /// 텍스트 크기별 fontSize와 lineHeight 매핑
  static const Map<int, TossTextSizeData> textSizeMap = {
    11: TossTextSizeData(fontSize: 11, lineHeight: 16.5),
    12: TossTextSizeData(fontSize: 12, lineHeight: 18),
    13: TossTextSizeData(fontSize: 13, lineHeight: 19.5),
    14: TossTextSizeData(fontSize: 14, lineHeight: 21),
    15: TossTextSizeData(fontSize: 15, lineHeight: 22.5),
    16: TossTextSizeData(fontSize: 16, lineHeight: 24),
    17: TossTextSizeData(fontSize: 17, lineHeight: 25.5),
    18: TossTextSizeData(fontSize: 18, lineHeight: 27),
    19: TossTextSizeData(fontSize: 19, lineHeight: 28),
    20: TossTextSizeData(fontSize: 20, lineHeight: 29),
    21: TossTextSizeData(fontSize: 21, lineHeight: 30),
    22: TossTextSizeData(fontSize: 22, lineHeight: 31),
    23: TossTextSizeData(fontSize: 23, lineHeight: 32),
    24: TossTextSizeData(fontSize: 24, lineHeight: 33),
    25: TossTextSizeData(fontSize: 25, lineHeight: 34),
    26: TossTextSizeData(fontSize: 26, lineHeight: 35),
    27: TossTextSizeData(fontSize: 27, lineHeight: 36),
    28: TossTextSizeData(fontSize: 28, lineHeight: 37),
    29: TossTextSizeData(fontSize: 29, lineHeight: 38),
    30: TossTextSizeData(fontSize: 30, lineHeight: 40),
    31: TossTextSizeData(fontSize: 31, lineHeight: 41),
    32: TossTextSizeData(fontSize: 32, lineHeight: 42),
    33: TossTextSizeData(fontSize: 33, lineHeight: 43),
    34: TossTextSizeData(fontSize: 34, lineHeight: 44),
    35: TossTextSizeData(fontSize: 35, lineHeight: 45),
    36: TossTextSizeData(fontSize: 36, lineHeight: 46),
    37: TossTextSizeData(fontSize: 37, lineHeight: 47),
    38: TossTextSizeData(fontSize: 38, lineHeight: 48),
    39: TossTextSizeData(fontSize: 39, lineHeight: 49),
    40: TossTextSizeData(fontSize: 40, lineHeight: 50),
    41: TossTextSizeData(fontSize: 41, lineHeight: 51),
    42: TossTextSizeData(fontSize: 42, lineHeight: 52),
  };

  /// 아이콘 크기별 height 매핑
  static const Map<int, double> iconSizeMap = {
    11: 12,
    12: 13,
    13: 14,
    14: 15,
    15: 17,
    16: 18,
    17: 19,
    18: 20,
    19: 21,
    20: 22,
    21: 24,
    22: 25,
    23: 26,
    24: 27,
    25: 28,
    26: 29,
    27: 31,
    28: 32,
    29: 33,
    30: 34,
    31: 35,
    32: 36,
    33: 38,
    34: 39,
    35: 40,
    36: 41,
    37: 42,
    38: 43,
    39: 44,
    40: 46,
    41: 47,
    42: 48,
  };

  // ============================================
  // Typography Rule Order (원본 TDS 기준)
  // ============================================

  /// 타이포그래피 규칙 순서
  static const List<String> typographyRuleOrder = [
    't1', 'st1', 'st2', 'st3', 't2', 'st4', 'st5', 'st6',
    't3', 'st7', 't4', 'st8', 'st9', 't5', 'st10', 't6',
    'st11', 't7', 'st12', 'st13',
  ];

  /// 기본 타이포그래피 규칙 크기 (px)
  static const List<int> defaultTypographyRule = [
    30, 29, 28, 27, 26, 25, 24, 23,
    22, 21, 20, 19, 18, 17, 16, 15,
    14, 13, 12, 11,
  ];

  // ============================================
  // Title Styles (t1 ~ t7)
  // 원본 TDS 매핑 기준
  // ============================================

  /// t1: 가장 큰 제목 (30px / 40px)
  ///
  /// 히어로 텍스트, 대형 헤더에 사용
  static TextStyle t1({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 30,
      lineHeight: 40,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// t2: 대제목 (26px / 35px)
  ///
  /// 페이지 제목, 섹션 헤더에 사용
  static TextStyle t2({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 26,
      lineHeight: 35,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// t3: 중제목 (22px / 31px)
  ///
  /// 카드 제목, 모달 헤더에 사용
  static TextStyle t3({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 22,
      lineHeight: 31,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// t4: 소제목 (20px / 29px)
  ///
  /// 리스트 아이템 제목, 강조 텍스트에 사용
  static TextStyle t4({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 20,
      lineHeight: 29,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// t5: 섹션 제목 (17px / 25.5px)
  ///
  /// 본문 강조, 버튼 텍스트에 사용
  static TextStyle t5({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 17,
      lineHeight: 25.5,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// t6: 리스트 제목 (15px / 22.5px)
  ///
  /// 작은 버튼, 탭 텍스트에 사용
  static TextStyle t6({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 15,
      lineHeight: 22.5,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// t7: 작은 제목 (13px / 19.5px)
  ///
  /// 작은 강조 텍스트, 배지 텍스트에 사용
  static TextStyle t7({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 13,
      lineHeight: 19.5,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  // ============================================
  // Subtitle Styles (st1 ~ st13)
  // 원본 TDS 매핑 기준
  // ============================================

  /// st1: 29px / 38px
  ///
  /// 대형 부제목, 강조 설명에 사용
  static TextStyle st1({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 29,
      lineHeight: 38,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st2: 28px / 37px
  static TextStyle st2({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 28,
      lineHeight: 37,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st3: 27px / 36px
  static TextStyle st3({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 27,
      lineHeight: 36,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st4: 25px / 34px
  static TextStyle st4({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 25,
      lineHeight: 34,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st5: 24px / 33px
  static TextStyle st5({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 24,
      lineHeight: 33,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st6: 23px / 32px
  static TextStyle st6({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 23,
      lineHeight: 32,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st7: 21px / 30px
  static TextStyle st7({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 21,
      lineHeight: 30,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st8: 19px / 28px
  static TextStyle st8({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 19,
      lineHeight: 28,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st9: 18px / 27px - 가장 많이 사용되는 본문 크기
  ///
  /// 기본 본문 텍스트, 설명 문구에 사용
  static TextStyle st9({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 18,
      lineHeight: 27,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st10: 16px / 24px
  ///
  /// 보조 본문 텍스트에 사용
  static TextStyle st10({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 16,
      lineHeight: 24,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st11: 14px / 21px - 라벨, 입력 필드 텍스트
  static TextStyle st11({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 14,
      lineHeight: 21,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st12: 12px / 18px - 캡션, 힌트 텍스트
  static TextStyle st12({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 12,
      lineHeight: 18,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  /// st13: 11px / 16.5px - 가장 작은 텍스트
  ///
  /// 작은 힌트, 타임스탬프에 사용
  static TextStyle st13({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    return _createStyle(
      fontSize: 11,
      lineHeight: 16.5,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  // ============================================
  // Convenience Methods (시맨틱 별칭)
  // ============================================

  /// 본문 기본 스타일 (st9와 동일 - 18px)
  static TextStyle body({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) =>
      st9(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
        context: context,
      );

  /// 캡션 스타일 (st12와 동일 - 12px)
  static TextStyle caption({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) =>
      st12(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
        context: context,
      );

  /// 라벨 스타일 (st11과 동일 - 14px)
  static TextStyle label({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) =>
      st11(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
        context: context,
      );

  /// 버튼 텍스트 스타일 (t5와 동일 - 17px, semiBold)
  static TextStyle button({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) =>
      t5(
        color: color,
        weight: weight ?? TossFontWeight.semiBold,
        letterSpacing: letterSpacing,
        decoration: decoration,
        context: context,
      );

  /// 힌트 텍스트 스타일 (st13과 동일 - 11px)
  static TextStyle hint({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) =>
      st13(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
        context: context,
      );

  // ============================================
  // Custom Size Builder
  // ============================================

  /// 커스텀 크기 텍스트 스타일 생성
  ///
  /// [size]는 11~42 범위의 정수여야 합니다.
  /// ```dart
  /// TossTextStyle.custom(size: 24, color: Colors.black)
  /// ```
  static TextStyle custom({
    required int size,
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    final sizeData = textSizeMap[size.clamp(11, 42)];
    if (sizeData == null) {
      // 범위 내이지만 매핑에 없는 경우 보간
      final fontSize = size.toDouble();
      final lineHeight = fontSize * 1.5;
      return _createStyle(
        fontSize: fontSize,
        lineHeight: lineHeight,
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
        context: context,
      );
    }
    return _createStyle(
      fontSize: sizeData.fontSize,
      lineHeight: sizeData.lineHeight,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
      decoration: decoration,
      context: context,
    );
  }

  // ============================================
  // Internal Helper Methods
  // ============================================

  /// TextStyle 생성 헬퍼
  static TextStyle _createStyle({
    required double fontSize,
    required double lineHeight,
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
    BuildContext? context,
  }) {
    double scaledFontSize = fontSize;
    double scaledLineHeight = lineHeight;

    // 접근성 스케일 적용
    if (context != null) {
      final textScaler = MediaQuery.textScalerOf(context);
      scaledFontSize = textScaler.scale(fontSize);
      scaledLineHeight = textScaler.scale(lineHeight);
    }

    return TextStyle(
      fontSize: scaledFontSize,
      height: scaledLineHeight / scaledFontSize,
      fontWeight: weight ?? TossFontWeight.regular,
      color: color,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      letterSpacing: letterSpacing ?? defaultLetterSpacing,
      decoration: decoration,
    );
  }

  // ============================================
  // Icon Size Helpers
  // ============================================

  /// 텍스트 크기에 맞는 아이콘 크기 반환
  ///
  /// ```dart
  /// Icon(Icons.check, size: TossTextStyle.iconSizeFor(17))
  /// ```
  static double iconSizeFor(int textSize) {
    return iconSizeMap[textSize.clamp(11, 42)] ?? textSize.toDouble();
  }

  /// t1에 맞는 아이콘 크기 (34px)
  static double get iconT1 => iconSizeMap[30]!;

  /// t2에 맞는 아이콘 크기 (29px)
  static double get iconT2 => iconSizeMap[26]!;

  /// t3에 맞는 아이콘 크기 (25px)
  static double get iconT3 => iconSizeMap[22]!;

  /// t4에 맞는 아이콘 크기 (22px)
  static double get iconT4 => iconSizeMap[20]!;

  /// t5에 맞는 아이콘 크기 (19px)
  static double get iconT5 => iconSizeMap[17]!;

  /// t6에 맞는 아이콘 크기 (17px)
  static double get iconT6 => iconSizeMap[15]!;

  /// t7에 맞는 아이콘 크기 (14px)
  static double get iconT7 => iconSizeMap[13]!;

  /// body(st9)에 맞는 아이콘 크기 (20px)
  static double get iconBody => iconSizeMap[18]!;

  /// label(st11)에 맞는 아이콘 크기 (15px)
  static double get iconLabel => iconSizeMap[14]!;

  /// caption(st12)에 맞는 아이콘 크기 (13px)
  static double get iconCaption => iconSizeMap[12]!;
}

/// 텍스트 크기 데이터 클래스
///
/// fontSize와 lineHeight를 함께 관리하는 데이터 클래스입니다.
class TossTextSizeData {
  /// TossTextSizeData 생성자
  const TossTextSizeData({
    required this.fontSize,
    required this.lineHeight,
  });

  /// 폰트 크기 (px)
  final double fontSize;

  /// 줄 높이 (px)
  final double lineHeight;

  /// height 비율 (lineHeight / fontSize)
  double get heightRatio => lineHeight / fontSize;
}

/// TextStyle 확장 - 접근성 지원
extension TossTextStyleAccessibility on TextStyle {
  /// MediaQuery의 textScaler를 적용한 TextStyle 반환
  ///
  /// ```dart
  /// TossTextStyle.t1().withAccessibility(context)
  /// ```
  TextStyle withAccessibility(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final scaledFontSize = textScaler.scale(fontSize ?? 14);
    final currentHeight = height ?? 1.5;
    final scaledLineHeight = scaledFontSize * currentHeight;

    return copyWith(
      fontSize: scaledFontSize,
      height: scaledLineHeight / scaledFontSize,
    );
  }

  /// 특정 스케일 팩터를 적용한 TextStyle 반환
  ///
  /// ```dart
  /// TossTextStyle.t1().withScale(1.2) // 120% 크기
  /// ```
  TextStyle withScale(double scaleFactor) {
    final scaledFontSize = (fontSize ?? 14) * scaleFactor;
    final currentHeight = height ?? 1.5;
    final scaledLineHeight = scaledFontSize * currentHeight;

    return copyWith(
      fontSize: scaledFontSize,
      height: scaledLineHeight / scaledFontSize,
    );
  }
}

/// iOS 접근성 스타일
///
/// iOS의 Dynamic Type에 대응하는 폰트 크기 프리셋
enum TossIOSFontA11yStyle {
  /// 기본 크기 (100%)
  large,

  /// xLarge (110%)
  xLarge,

  /// xxLarge (120%)
  xxLarge,

  /// xxxLarge (135%)
  xxxLarge,

  /// 접근성 Medium (160%)
  a11yMedium,

  /// 접근성 Large (190%)
  a11yLarge,

  /// 접근성 xLarge (235%)
  a11yXLarge,

  /// 접근성 xxLarge (275%)
  a11yXXLarge,

  /// 접근성 xxxLarge (310%)
  a11yXXXLarge,
}

/// iOS 접근성 폰트 스케일 헬퍼
abstract final class TossIOSFontScale {
  TossIOSFontScale._();

  /// iOS 폰트 스케일 값 (퍼센트)
  static const Map<TossIOSFontA11yStyle, int> scales = {
    TossIOSFontA11yStyle.large: 100,
    TossIOSFontA11yStyle.xLarge: 110,
    TossIOSFontA11yStyle.xxLarge: 120,
    TossIOSFontA11yStyle.xxxLarge: 135,
    TossIOSFontA11yStyle.a11yMedium: 160,
    TossIOSFontA11yStyle.a11yLarge: 190,
    TossIOSFontA11yStyle.a11yXLarge: 235,
    TossIOSFontA11yStyle.a11yXXLarge: 275,
    TossIOSFontA11yStyle.a11yXXXLarge: 310,
  };

  /// iOS 접근성 스타일별 타이포그래피 규칙 크기
  ///
  /// 원본 TDS의 iosTypographyRules를 기반으로 함
  static const Map<TossIOSFontA11yStyle, List<int>> typographyRules = {
    TossIOSFontA11yStyle.large: [
      30, 29, 28, 27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11
    ],
    TossIOSFontA11yStyle.xLarge: [
      32, 31, 30, 29, 28, 27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13
    ],
    TossIOSFontA11yStyle.xxLarge: [
      34, 33, 32, 31, 30, 29, 28, 27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15
    ],
    TossIOSFontA11yStyle.xxxLarge: [
      36, 35, 34, 33, 32, 31, 30, 29, 28, 27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17
    ],
    TossIOSFontA11yStyle.a11yMedium: [
      40, 39, 38, 37, 36, 36, 35, 34, 33, 32, 31, 30, 28, 27, 26, 24, 23, 21, 20, 19
    ],
    TossIOSFontA11yStyle.a11yLarge: [
      41, 40, 39, 38, 38, 38, 37, 37, 36, 36, 35, 34, 33, 32, 30, 28, 26, 24, 22, 21
    ],
    TossIOSFontA11yStyle.a11yXLarge: [
      41, 41, 40, 40, 40, 40, 39, 39, 39, 39, 38, 38, 37, 36, 34, 31, 29, 27, 25, 24
    ],
    TossIOSFontA11yStyle.a11yXXLarge: [
      42, 42, 41, 41, 41, 41, 40, 40, 40, 40, 39, 39, 38, 38, 37, 34, 32, 30, 28, 27
    ],
    TossIOSFontA11yStyle.a11yXXXLarge: [
      42, 42, 41, 41, 41, 41, 40, 40, 40, 40, 40, 40, 39, 39, 39, 37, 36, 34, 32, 31
    ],
  };

  /// 스케일 팩터를 double로 반환
  static double getScaleFactor(TossIOSFontA11yStyle style) {
    return (scales[style] ?? 100) / 100.0;
  }

  /// 특정 타이포그래피 규칙의 폰트 크기를 iOS 접근성 스타일에 맞게 반환
  ///
  /// [ruleIndex]는 0~19 범위 (t1=0, st1=1, ..., st13=19)
  static int getFontSizeForRule(TossIOSFontA11yStyle style, int ruleIndex) {
    final rules = typographyRules[style] ?? typographyRules[TossIOSFontA11yStyle.large]!;
    return rules[ruleIndex.clamp(0, 19)];
  }
}
