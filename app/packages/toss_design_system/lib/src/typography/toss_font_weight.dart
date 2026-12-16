import 'package:material_ui/material_ui.dart';

/// 토스 폰트 굵기 상수
///
/// 토스 디자인 시스템에서 사용하는 폰트 굵기입니다.
///
/// ## 기본 사용법
/// ```dart
/// TossTextStyle.t1(weight: TossFontWeight.bold)
/// TossTextStyle.body(weight: TossFontWeight.medium)
/// ```
///
/// ## 주요 굵기
/// - [regular] (400): 기본 본문 텍스트
/// - [medium] (500): 약간의 강조가 필요한 텍스트
/// - [semiBold] (600): 버튼, 라벨 등 강조 텍스트
/// - [bold] (700): 제목, 헤더 등 강한 강조
abstract final class TossFontWeight {
  TossFontWeight._();

  // ============================================
  // Font Weight Constants
  // ============================================

  /// Thin (100)
  ///
  /// 매우 가는 굵기. 대형 디스플레이 텍스트에서 사용.
  static const FontWeight thin = FontWeight.w100;

  /// Extra Light (200)
  ///
  /// 아주 가벼운 굵기.
  static const FontWeight extraLight = FontWeight.w200;

  /// Light (300)
  ///
  /// 가벼운 굵기. 보조 텍스트에 사용 가능.
  static const FontWeight light = FontWeight.w300;

  /// Regular (400) - 기본 굵기
  ///
  /// 대부분의 본문 텍스트에 사용되는 기본 굵기.
  /// TossTextStyle의 기본값입니다.
  static const FontWeight regular = FontWeight.w400;

  /// Medium (500)
  ///
  /// 약간의 강조가 필요한 텍스트에 사용.
  /// 목록 아이템, 부제목 등에 적합.
  static const FontWeight medium = FontWeight.w500;

  /// Semi Bold (600)
  ///
  /// 버튼, 탭, 라벨 등 UI 요소의 텍스트에 사용.
  /// TossButton의 기본 텍스트 굵기입니다.
  static const FontWeight semiBold = FontWeight.w600;

  /// Bold (700)
  ///
  /// 제목, 헤더 등 강한 강조가 필요한 텍스트에 사용.
  static const FontWeight bold = FontWeight.w700;

  /// Extra Bold (800)
  ///
  /// 매우 강한 강조. 특수한 경우에만 사용.
  static const FontWeight extraBold = FontWeight.w800;

  /// Black (900)
  ///
  /// 가장 굵은 굵기. 히어로 텍스트, 로고 등에 사용.
  static const FontWeight black = FontWeight.w900;

  // ============================================
  // Weight Value Getters
  // ============================================

  /// FontWeight를 int 값으로 반환
  ///
  /// ```dart
  /// TossFontWeight.valueOf(TossFontWeight.bold) // 700
  /// ```
  static int valueOf(FontWeight weight) {
    return weight.index * 100 + 100;
  }

  /// int 값을 FontWeight로 변환
  ///
  /// ```dart
  /// TossFontWeight.fromValue(700) // FontWeight.w700
  /// ```
  static FontWeight fromValue(int value) {
    final index = ((value - 100) ~/ 100).clamp(0, 8);
    return FontWeight.values[index];
  }

  // ============================================
  // Semantic Weight Aliases
  // ============================================

  /// 본문 텍스트 굵기 (regular와 동일)
  static const FontWeight body = regular;

  /// 제목 텍스트 굵기 (bold와 동일)
  static const FontWeight title = bold;

  /// 버튼 텍스트 굵기 (semiBold와 동일)
  static const FontWeight button = semiBold;

  /// 라벨 텍스트 굵기 (medium와 동일)
  static const FontWeight labelWeight = medium;

  /// 캡션 텍스트 굵기 (regular와 동일)
  static const FontWeight caption = regular;

  /// 강조 텍스트 굵기 (semiBold와 동일)
  static const FontWeight emphasis = semiBold;

  // ============================================
  // Font Weight List
  // ============================================

  /// 모든 FontWeight 목록 (thin부터 black까지)
  static const List<FontWeight> all = [
    thin,
    extraLight,
    light,
    regular,
    medium,
    semiBold,
    bold,
    extraBold,
    black,
  ];

  /// 토스에서 주로 사용하는 FontWeight 목록
  static const List<FontWeight> common = [
    regular,
    medium,
    semiBold,
    bold,
  ];

  // ============================================
  // Font Weight Names
  // ============================================

  /// FontWeight의 이름을 반환
  ///
  /// ```dart
  /// TossFontWeight.nameOf(TossFontWeight.bold) // 'Bold'
  /// ```
  static String nameOf(FontWeight weight) {
    return _weightNames[weight] ?? 'Unknown';
  }

  static final Map<FontWeight, String> _weightNames = {
    thin: 'Thin',
    extraLight: 'ExtraLight',
    light: 'Light',
    regular: 'Regular',
    medium: 'Medium',
    semiBold: 'SemiBold',
    bold: 'Bold',
    extraBold: 'ExtraBold',
    black: 'Black',
  };
}

/// FontWeight 확장
extension TossFontWeightExtension on FontWeight {
  /// FontWeight를 int 값으로 반환
  int get value => TossFontWeight.valueOf(this);

  /// FontWeight의 이름을 반환
  String get name => TossFontWeight.nameOf(this);

  /// 더 굵은 FontWeight 반환 (최대 black)
  FontWeight get bolder {
    final nextIndex = (index + 1).clamp(0, 8);
    return FontWeight.values[nextIndex];
  }

  /// 더 가는 FontWeight 반환 (최소 thin)
  FontWeight get lighter {
    final prevIndex = (index - 1).clamp(0, 8);
    return FontWeight.values[prevIndex];
  }

  /// regular보다 굵은지 확인
  bool get isBold => index >= FontWeight.w500.index;

  /// regular보다 가는지 확인
  bool get isLight => index < FontWeight.w400.index;
}
