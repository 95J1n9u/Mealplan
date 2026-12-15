import 'package:material_ui/material_ui.dart';

/// 브랜드 색 (디자인 시안 "든든이" 보드와 같은 값).
class BrandColors {
  /// 그릇 초록: 주 버튼, 강조. 흰 글자와 대비 5:1 이상
  static const bowl = Color(0xFF1A7A50);

  /// 깊은 초록: 본문 글자
  static const ink = Color(0xFF14382A);

  /// 머리띠 주황: 포인트 색. 글자색으로는 쓰지 않아요 (흰 배경 대비 부족)
  static const band = Color(0xFFFF7A45);

  /// 밥 크림: 화면 배경
  static const cream = Color(0xFFFFF8EC);

  /// 연두: 강조 배경, 말풍선
  static const leaf = Color(0xFFE3F4EA);

  /// 보조 글자
  static const muted = Color(0xFF3D5A4C);

  /// 카드 테두리
  static const line = Color(0xFFE8DFC9);
}

/// 제목 글꼴 (Jua, OFL). 본문은 기기 기본 한글 글꼴을 써요.
const headingFont = 'Jua';

/// 탄단지 색: 화면 어디서나 같은 색을 써요.
class MacroColors {
  static const protein = Color(0xFFE0614A);
  static const carb = Color(0xFFE9A23B);
  static const fat = Color(0xFF4A90C2);
  static const kcal = BrandColors.bowl;
}

ThemeData appTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: BrandColors.bowl,
    primary: BrandColors.bowl,
    onPrimary: Colors.white,
    primaryContainer: BrandColors.leaf,
    onPrimaryContainer: BrandColors.ink,
    secondary: BrandColors.band,
    onSecondary: BrandColors.ink,
    surface: BrandColors.cream,
    onSurface: BrandColors.ink,
    onSurfaceVariant: BrandColors.muted,
    outlineVariant: BrandColors.line,
  );
  final base = ThemeData(colorScheme: scheme).textTheme;
  TextStyle? heading(TextStyle? s) =>
      s?.copyWith(fontFamily: headingFont, fontWeight: FontWeight.w400);
  final textTheme = base
      .copyWith(
        displaySmall: heading(base.displaySmall),
        headlineLarge: heading(base.headlineLarge),
        headlineMedium: heading(base.headlineMedium),
        headlineSmall: heading(base.headlineSmall),
        titleLarge: heading(base.titleLarge),
      )
      .apply(bodyColor: BrandColors.ink, displayColor: BrandColors.ink);
  return ThemeData(
    colorScheme: scheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: const TextStyle(
        fontFamily: headingFont,
        fontSize: 22,
        color: BrandColors.ink,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: BrandColors.leaf,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: BrandColors.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      isDense: true,
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}
