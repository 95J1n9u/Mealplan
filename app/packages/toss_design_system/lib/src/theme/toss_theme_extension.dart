import 'package:material_ui/material_ui.dart';
import '../colors/toss_adaptive_colors.dart';
import '../typography/toss_text_style.dart';

/// 토스 테마 확장
///
/// ThemeData의 extensions로 추가되어 토스 전용 테마 값에 접근할 수 있습니다.
/// 커스텀 프라이머리 색상을 지원합니다.
///
/// ## 기본 사용법
/// ```dart
/// final extension = Theme.of(context).extension<TossThemeExtension>()!;
/// Container(color: extension.colors.background)
/// Text('안녕', style: extension.textStyles.t1())
/// ```
///
/// ## BuildContext extension 사용 (권장)
/// ```dart
/// Container(color: context.tossColors.primary)  // 커스텀 가능!
/// Text('안녕', style: context.tossTextStyles.t1())
/// ```
///
/// ## 커스텀 프라이머리 색상
/// ```dart
/// MaterialApp(
///   theme: TossTheme.light(primaryColor: Color(0xFF10B981)),
/// )
/// // 이제 context.tossColors.primary가 그린 색상!
/// ```
class TossThemeExtension extends ThemeExtension<TossThemeExtension> {
  /// TossThemeExtension 생성자
  const TossThemeExtension({
    required this.colors,
    required this.brightness,
  });

  /// 적응형 색상 (커스텀 primary 포함)
  final TossAdaptiveColors colors;

  /// 테마 밝기
  final Brightness brightness;

  /// 텍스트 스타일 접근자
  TossTextStyles get textStyles => TossTextStyles.fromBrightness(brightness);

  // ============================================
  // Factory Methods with Primary Color
  // ============================================

  /// Light 테마 생성 (커스텀 primary 지원)
  ///
  /// ```dart
  /// TossThemeExtension.createLight(primaryColor: Color(0xFF10B981))
  /// ```
  static TossThemeExtension createLight({Color? primaryColor}) {
    return TossThemeExtension(
      colors: TossAdaptiveColors.createLight(primaryColor: primaryColor),
      brightness: Brightness.light,
    );
  }

  /// Dark 테마 생성 (커스텀 primary 지원)
  ///
  /// ```dart
  /// TossThemeExtension.createDark(primaryColor: Color(0xFF10B981))
  /// ```
  static TossThemeExtension createDark({Color? primaryColor}) {
    return TossThemeExtension(
      colors: TossAdaptiveColors.createDark(primaryColor: primaryColor),
      brightness: Brightness.dark,
    );
  }

  // ============================================
  // Default Instances (Toss Blue)
  // ============================================

  /// Light 테마용 (기본 토스 블루)
  static TossThemeExtension get light => createLight();

  /// Dark 테마용 (기본 토스 블루)
  static TossThemeExtension get dark => createDark();

  @override
  TossThemeExtension copyWith({
    TossAdaptiveColors? colors,
    Brightness? brightness,
  }) {
    return TossThemeExtension(
      colors: colors ?? this.colors,
      brightness: brightness ?? this.brightness,
    );
  }

  @override
  TossThemeExtension lerp(TossThemeExtension? other, double t) {
    if (other is! TossThemeExtension) {
      return this;
    }
    // 색상은 discrete하게 전환 (t < 0.5면 this, 아니면 other)
    return t < 0.5 ? this : other;
  }
}

/// 토스 텍스트 스타일 접근자
///
/// context.tossTextStyles를 통해 접근합니다.
///
/// ```dart
/// Text('제목', style: context.tossTextStyles.t1())
/// Text('본문', style: context.tossTextStyles.body(color: TossColors.grey700))
/// ```
class TossTextStyles {
  /// 기본 생성자
  const TossTextStyles();

  /// Brightness 기반 팩토리 (향후 테마별 스타일 확장용)
  // ignore: avoid_unused_constructor_parameters
  factory TossTextStyles.fromBrightness(Brightness brightness) {
    // 현재는 brightness에 따른 차이가 없지만,
    // 향후 다크 모드에서 다른 텍스트 스타일을 사용할 경우를 위해 준비
    return const TossTextStyles();
  }

  // ============================================
  // Title Styles (t1 ~ t7)
  // ============================================

  /// t1: 가장 큰 제목 (30px / 40px)
  TextStyle t1({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.t1(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// t2: 대제목 (26px / 35px)
  TextStyle t2({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.t2(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// t3: 중제목 (22px / 31px)
  TextStyle t3({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.t3(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// t4: 소제목 (20px / 29px)
  TextStyle t4({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.t4(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// t5: 섹션 제목 (17px / 25.5px)
  TextStyle t5({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.t5(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// t6: 리스트 제목 (15px / 22.5px)
  TextStyle t6({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.t6(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// t7: 작은 제목 (13px / 19.5px)
  TextStyle t7({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.t7(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  // ============================================
  // Subtitle Styles (st1 ~ st13)
  // ============================================

  /// st1: 29px / 38px
  TextStyle st1({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st1(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st2: 28px / 37px
  TextStyle st2({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st2(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st3: 27px / 36px
  TextStyle st3({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st3(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st4: 25px / 34px
  TextStyle st4({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st4(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st5: 24px / 33px
  TextStyle st5({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st5(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st6: 23px / 32px
  TextStyle st6({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st6(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st7: 21px / 30px
  TextStyle st7({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st7(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st8: 19px / 28px
  TextStyle st8({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st8(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st9: 18px / 27px - 가장 많이 사용되는 본문 크기
  TextStyle st9({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st9(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st10: 16px / 24px
  TextStyle st10({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st10(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st11: 14px / 21px
  TextStyle st11({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st11(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st12: 12px / 18px
  TextStyle st12({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st12(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// st13: 11px / 16.5px
  TextStyle st13({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.st13(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  // ============================================
  // Semantic Aliases
  // ============================================

  /// 본문 기본 스타일 (st9와 동일 - 18px)
  TextStyle body({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.body(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// 캡션 스타일 (st12와 동일 - 12px)
  TextStyle caption({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.caption(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// 라벨 스타일 (st11과 동일 - 14px)
  TextStyle label({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.label(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// 버튼 텍스트 스타일 (t5 semiBold - 17px)
  TextStyle button({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.button(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// 힌트 텍스트 스타일 (st13과 동일 - 11px)
  TextStyle hint({
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.hint(
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  /// 커스텀 크기 텍스트 스타일 생성
  TextStyle custom({
    required int size,
    Color? color,
    FontWeight? weight,
    double? letterSpacing,
    TextDecoration? decoration,
  }) =>
      TossTextStyle.custom(
        size: size,
        color: color,
        weight: weight,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );
}
