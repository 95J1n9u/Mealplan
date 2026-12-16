import 'package:material_ui/material_ui.dart';

/// 커스텀 프라이머리 색상 팔레트
///
/// 하나의 seed color로 50~900 단계의 색상 팔레트를 자동 생성합니다.
/// 토스 디자인 시스템의 색상 규칙을 따르며, Light/Dark 테마 모두 지원합니다.
///
/// ```dart
/// final palette = TossPrimaryPalette(Color(0xFF10B981));
///
/// palette.shade500  // seed color (메인)
/// palette.shade50   // 가장 밝은 색 (배경용)
/// palette.shade600  // pressed 상태용
/// palette.shade900  // 가장 어두운 색
/// ```
class TossPrimaryPalette {
  /// seed color로 팔레트 생성
  TossPrimaryPalette(this.seed) {
    _generatePalette();
  }

  /// 기본 토스 블루 팔레트
  static final TossPrimaryPalette tossBlue = TossPrimaryPalette(
    const Color(0xFF3182F6),
  );

  /// seed 색상 (팔레트의 500 단계)
  final Color seed;

  // Light theme colors
  late final Color _shade50;
  late final Color _shade100;
  late final Color _shade200;
  late final Color _shade300;
  late final Color _shade400;
  late final Color _shade500;
  late final Color _shade600;
  late final Color _shade700;
  late final Color _shade800;
  late final Color _shade900;

  // Dark theme colors (밝기 반전)
  late final Color _darkShade50;
  late final Color _darkShade100;
  late final Color _darkShade200;
  late final Color _darkShade300;
  late final Color _darkShade400;
  late final Color _darkShade500;
  late final Color _darkShade600;
  late final Color _darkShade700;
  late final Color _darkShade800;
  late final Color _darkShade900;

  // ============================================
  // Light Theme Shades
  // ============================================

  /// 가장 밝은 색 - 배경, 호버 상태
  Color get shade50 => _shade50;

  /// 매우 밝은 색 - disabled 배경
  Color get shade100 => _shade100;

  /// 밝은 색 - weak 버튼 배경
  Color get shade200 => _shade200;

  /// 연한 색
  Color get shade300 => _shade300;

  /// 중간 밝은 색
  Color get shade400 => _shade400;

  /// 기본 색 (seed color) - Primary 버튼, 주요 액션
  Color get shade500 => _shade500;

  /// 중간 어두운 색 - pressed 상태, 호버
  Color get shade600 => _shade600;

  /// 어두운 색
  Color get shade700 => _shade700;

  /// 매우 어두운 색
  Color get shade800 => _shade800;

  /// 가장 어두운 색 - 텍스트, 강조
  Color get shade900 => _shade900;

  // ============================================
  // Dark Theme Shades
  // ============================================

  /// Dark 테마용 50 (어두운 배경)
  Color get darkShade50 => _darkShade50;

  /// Dark 테마용 100
  Color get darkShade100 => _darkShade100;

  /// Dark 테마용 200
  Color get darkShade200 => _darkShade200;

  /// Dark 테마용 300
  Color get darkShade300 => _darkShade300;

  /// Dark 테마용 400
  Color get darkShade400 => _darkShade400;

  /// Dark 테마용 500 (메인)
  Color get darkShade500 => _darkShade500;

  /// Dark 테마용 600
  Color get darkShade600 => _darkShade600;

  /// Dark 테마용 700
  Color get darkShade700 => _darkShade700;

  /// Dark 테마용 800
  Color get darkShade800 => _darkShade800;

  /// Dark 테마용 900 (밝은 텍스트)
  Color get darkShade900 => _darkShade900;

  // ============================================
  // Palette Generation
  // ============================================

  void _generatePalette() {
    final hsl = HSLColor.fromColor(seed);

    // Light theme: 밝기(lightness)를 조정하여 팔레트 생성
    // 50은 가장 밝고 (lightness ~0.95), 900은 가장 어둡다 (lightness ~0.2)
    _shade50 = _adjustLightness(hsl, 0.95);
    _shade100 = _adjustLightness(hsl, 0.88);
    _shade200 = _adjustLightness(hsl, 0.78);
    _shade300 = _adjustLightness(hsl, 0.68);
    _shade400 = _adjustLightness(hsl, 0.58);
    _shade500 = seed; // 원래 색상 유지
    _shade600 = _adjustLightness(hsl, hsl.lightness * 0.85);
    _shade700 = _adjustLightness(hsl, hsl.lightness * 0.70);
    _shade800 = _adjustLightness(hsl, hsl.lightness * 0.55);
    _shade900 = _adjustLightness(hsl, hsl.lightness * 0.40);

    // Dark theme: 토스 다크 테마처럼 색상 팔레트 조정
    // 다크 테마에서는 50이 어둡고 900이 밝음
    _darkShade50 = _adjustForDark(hsl, 0.15);
    _darkShade100 = _adjustForDark(hsl, 0.20);
    _darkShade200 = _adjustForDark(hsl, 0.28);
    _darkShade300 = _adjustForDark(hsl, 0.36);
    _darkShade400 = _adjustForDark(hsl, 0.44);
    _darkShade500 = _adjustForDark(hsl, 0.52); // 다크 테마 메인
    _darkShade600 = _adjustForDark(hsl, 0.60);
    _darkShade700 = _adjustForDark(hsl, 0.70);
    _darkShade800 = _adjustForDark(hsl, 0.80);
    _darkShade900 = _adjustForDark(hsl, 0.90);
  }

  /// lightness를 조정하여 새 색상 생성
  Color _adjustLightness(HSLColor hsl, double lightness) {
    return hsl
        .withLightness(lightness.clamp(0.0, 1.0))
        .toColor();
  }

  /// 다크 테마용 색상 생성 (채도와 밝기 조정)
  Color _adjustForDark(HSLColor hsl, double lightness) {
    // 다크 테마에서는 채도를 약간 낮추고 밝기 조정
    final adjustedSaturation = (hsl.saturation * 0.9).clamp(0.0, 1.0);
    return HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      adjustedSaturation,
      lightness.clamp(0.0, 1.0),
    ).toColor();
  }

  // ============================================
  // Utility Methods
  // ============================================

  /// Light 테마용 색상 리스트
  List<Color> get lightShades => [
        _shade50,
        _shade100,
        _shade200,
        _shade300,
        _shade400,
        _shade500,
        _shade600,
        _shade700,
        _shade800,
        _shade900,
      ];

  /// Dark 테마용 색상 리스트
  List<Color> get darkShades => [
        _darkShade50,
        _darkShade100,
        _darkShade200,
        _darkShade300,
        _darkShade400,
        _darkShade500,
        _darkShade600,
        _darkShade700,
        _darkShade800,
        _darkShade900,
      ];

  /// 특정 단계의 색상 반환 (Light)
  Color shadeAt(int shade) {
    return switch (shade) {
      50 => _shade50,
      100 => _shade100,
      200 => _shade200,
      300 => _shade300,
      400 => _shade400,
      500 => _shade500,
      600 => _shade600,
      700 => _shade700,
      800 => _shade800,
      900 => _shade900,
      _ => _shade500,
    };
  }

  /// 특정 단계의 색상 반환 (Dark)
  Color darkShadeAt(int shade) {
    return switch (shade) {
      50 => _darkShade50,
      100 => _darkShade100,
      200 => _darkShade200,
      300 => _darkShade300,
      400 => _darkShade400,
      500 => _darkShade500,
      600 => _darkShade600,
      700 => _darkShade700,
      800 => _darkShade800,
      900 => _darkShade900,
      _ => _darkShade500,
    };
  }

  /// MaterialColor 생성 (Material 위젯 호환)
  MaterialColor toMaterialColor() {
    return MaterialColor(seed.value, {
      50: _shade50,
      100: _shade100,
      200: _shade200,
      300: _shade300,
      400: _shade400,
      500: _shade500,
      600: _shade600,
      700: _shade700,
      800: _shade800,
      900: _shade900,
    });
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TossPrimaryPalette && other.seed == seed;
  }

  @override
  int get hashCode => seed.hashCode;

  @override
  String toString() => 'TossPrimaryPalette(seed: $seed)';
}
