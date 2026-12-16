import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../colors/toss_colors.dart';
import '../colors/toss_adaptive_colors.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_theme_extension.dart';

/// 토스 테마
///
/// Material 테마와 통합된 토스 디자인 시스템 테마입니다.
///
/// ## 기본 사용법
/// ```dart
/// MaterialApp(
///   theme: TossTheme.light(),
///   darkTheme: TossTheme.dark(),
///   themeMode: ThemeMode.system,
/// )
/// ```
///
/// ## 커스텀 프라이머리 색상
/// ```dart
/// MaterialApp(
///   theme: TossTheme.light(primaryColor: Colors.purple),
/// )
/// ```
///
/// ## 위젯에서 사용
/// ```dart
/// Text('안녕', style: context.tossTextStyles.t1())
/// Container(color: context.tossColors.blue500)
/// ```
abstract final class TossTheme {
  TossTheme._();

  // ============================================
  // Color Helpers (alpha 적용)
  // ============================================

  static Color _withAlpha(Color color, double opacity) {
    return color.withValues(alpha: opacity);
  }

  // ============================================
  // Light Theme
  // ============================================

  /// Light 테마
  static ThemeData light({
    Color? primaryColor,
    String? fontFamily,
  }) {
    final primary = primaryColor ?? TossColors.blue500;
    final colors = TossAdaptiveColors.createLight(primaryColor: primaryColor);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily ?? TossTextStyle.fontFamily,
      fontFamilyFallback: TossTextStyle.fontFamilyFallback,

      // Color Scheme
      colorScheme: ColorScheme.light(
        primary: primary,
        onPrimary: TossColors.white,
        primaryContainer: TossColors.blue50,
        onPrimaryContainer: TossColors.blue900,
        secondary: TossColors.grey700,
        onSecondary: TossColors.white,
        secondaryContainer: TossColors.grey100,
        onSecondaryContainer: TossColors.grey900,
        tertiary: TossColors.teal500,
        onTertiary: TossColors.white,
        tertiaryContainer: TossColors.teal50,
        onTertiaryContainer: TossColors.teal900,
        error: TossColors.red500,
        onError: TossColors.white,
        errorContainer: TossColors.red50,
        onErrorContainer: TossColors.red900,
        surface: colors.background,
        onSurface: colors.grey900,
        surfaceContainerHighest: colors.grey100,
        onSurfaceVariant: colors.grey600,
        outline: colors.grey300,
        outlineVariant: colors.grey200,
        shadow: _withAlpha(TossColors.black, 0.1),
        scrim: _withAlpha(TossColors.black, 0.3),
      ),

      // Text Theme (TossTextStyle 매핑)
      textTheme: _buildTextTheme(colors),

      // Scaffold
      scaffoldBackgroundColor: colors.background,

      // AppBar
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.grey900,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TossTextStyle.t6(
          color: colors.grey900,
          weight: TossFontWeight.semiBold,
        ),
        iconTheme: IconThemeData(color: colors.grey900),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
      ),

      // Card
      cardTheme: CardThemeData(
        color: colors.layeredBackground,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        margin: EdgeInsets.zero,
      ),

      // Elevated Button
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: TossColors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: TossTextStyle.t6(weight: TossFontWeight.semiBold),
        ),
      ),

      // Text Button
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: TossTextStyle.t6(weight: TossFontWeight.medium),
        ),
      ),

      // Outlined Button
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.grey700,
          side: BorderSide(color: colors.grey300),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: TossTextStyle.t6(weight: TossFontWeight.medium),
        ),
      ),

      // Input Decoration
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.grey50,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: TossColors.red500, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: TossColors.red500, width: 2),
        ),
        hintStyle: TossTextStyle.st9(color: colors.grey500),
        labelStyle: TossTextStyle.st11(color: colors.grey600),
        errorStyle: TossTextStyle.st12(color: TossColors.red500),
      ),

      // Divider
      dividerTheme: DividerThemeData(
        color: colors.hairlineBorder,
        thickness: 0.5,
        space: 0,
      ),

      // Bottom Sheet
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.layeredBackground,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        showDragHandle: false,
        dragHandleColor: colors.grey300,
        dragHandleSize: const Size(40, 4),
      ),

      // Dialog
      dialogTheme: DialogThemeData(
        backgroundColor: colors.layeredBackground,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        titleTextStyle: TossTextStyle.t5(
          color: colors.grey900,
          weight: TossFontWeight.semiBold,
        ),
        contentTextStyle: TossTextStyle.st9(color: colors.grey700),
      ),

      // Snackbar
      snackBarTheme: SnackBarThemeData(
        backgroundColor: _withAlpha(colors.grey900, 0.9),
        contentTextStyle: TossTextStyle.st10(color: TossColors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        behavior: SnackBarBehavior.floating,
      ),

      // Chip
      chipTheme: ChipThemeData(
        backgroundColor: colors.grey100,
        selectedColor: _withAlpha(primary, 0.15),
        labelStyle: TossTextStyle.st11(color: colors.grey700),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),

      // Tab Bar
      tabBarTheme: TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: colors.grey500,
        labelStyle: TossTextStyle.st10(weight: TossFontWeight.semiBold),
        unselectedLabelStyle: TossTextStyle.st10(),
        indicatorColor: primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
      ),

      // Navigation Bar
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.background,
        elevation: 0,
        indicatorColor: _withAlpha(primary, 0.15),
        labelTextStyle: WidgetStatePropertyAll(
          TossTextStyle.st13(weight: TossFontWeight.medium),
        ),
      ),

      // Switch
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TossColors.white;
          }
          return colors.grey400;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary;
          }
          return colors.grey200;
        }),
      ),

      // Checkbox
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary;
          }
          return Colors.transparent;
        }),
        checkColor: const WidgetStatePropertyAll(TossColors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
        side: BorderSide(color: colors.grey400, width: 2),
      ),

      // Radio
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary;
          }
          return colors.grey400;
        }),
      ),

      // Progress Indicator
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: colors.grey200,
        circularTrackColor: colors.grey200,
      ),

      // Slider
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: colors.grey200,
        thumbColor: primary,
        overlayColor: _withAlpha(primary, 0.12),
      ),

      // Extensions
      extensions: [
        TossThemeExtension.createLight(primaryColor: primaryColor),
      ],
    );
  }

  // ============================================
  // Dark Theme
  // ============================================

  /// Dark 테마
  static ThemeData dark({
    Color? primaryColor,
    String? fontFamily,
  }) {
    final primary = primaryColor ?? TossColors.blue500;
    final colors = TossAdaptiveColors.createDark(primaryColor: primaryColor);

    // Dark mode specific colors
    const darkError = Color(0xFFF04251);
    const darkPrimaryContainer = Color(0xFF202C4D);
    const darkOnPrimaryContainer = Color(0xFFC8E7FF);
    const darkTertiaryContainer = Color(0xFF203537);
    const darkOnTertiaryContainer = Color(0xFFD6FCFF);
    const darkErrorContainer = Color(0xFF3C2020);
    const darkOnErrorContainer = Color(0xFFFFD1D3);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily ?? TossTextStyle.fontFamily,
      fontFamilyFallback: TossTextStyle.fontFamilyFallback,

      // Color Scheme
      colorScheme: ColorScheme.dark(
        primary: primary,
        onPrimary: TossColors.white,
        primaryContainer: darkPrimaryContainer,
        onPrimaryContainer: darkOnPrimaryContainer,
        secondary: colors.grey700,
        onSecondary: colors.grey900,
        secondaryContainer: colors.grey200,
        onSecondaryContainer: colors.grey800,
        tertiary: TossColors.teal500,
        onTertiary: TossColors.white,
        tertiaryContainer: darkTertiaryContainer,
        onTertiaryContainer: darkOnTertiaryContainer,
        error: darkError,
        onError: TossColors.white,
        errorContainer: darkErrorContainer,
        onErrorContainer: darkOnErrorContainer,
        surface: colors.background,
        onSurface: colors.grey900,
        surfaceContainerHighest: colors.grey200,
        onSurfaceVariant: colors.grey600,
        outline: colors.grey400,
        outlineVariant: colors.grey300,
        shadow: _withAlpha(TossColors.black, 0.3),
        scrim: _withAlpha(TossColors.black, 0.5),
      ),

      // Text Theme (TossTextStyle 매핑)
      textTheme: _buildTextTheme(colors),

      // Scaffold
      scaffoldBackgroundColor: colors.background,

      // AppBar
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.grey900,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TossTextStyle.t6(
          color: colors.grey900,
          weight: TossFontWeight.semiBold,
        ),
        iconTheme: IconThemeData(color: colors.grey900),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),

      // Card
      cardTheme: CardThemeData(
        color: colors.layeredBackground,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        margin: EdgeInsets.zero,
      ),

      // Elevated Button
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: TossColors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: TossTextStyle.t6(weight: TossFontWeight.semiBold),
        ),
      ),

      // Text Button
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: TossTextStyle.t6(weight: TossFontWeight.medium),
        ),
      ),

      // Outlined Button
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.grey700,
          side: BorderSide(color: colors.grey400),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: TossTextStyle.t6(weight: TossFontWeight.medium),
        ),
      ),

      // Input Decoration
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.floatBackground,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkError, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkError, width: 2),
        ),
        hintStyle: TossTextStyle.st9(color: colors.grey500),
        labelStyle: TossTextStyle.st11(color: colors.grey600),
        errorStyle: TossTextStyle.st12(color: darkError),
      ),

      // Divider
      dividerTheme: DividerThemeData(
        color: colors.hairlineBorder,
        thickness: 0.5,
        space: 0,
      ),

      // Bottom Sheet
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.layeredBackground,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        showDragHandle: false,
        dragHandleColor: colors.grey400,
        dragHandleSize: const Size(40, 4),
      ),

      // Dialog
      dialogTheme: DialogThemeData(
        backgroundColor: colors.layeredBackground,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        titleTextStyle: TossTextStyle.t5(
          color: colors.grey900,
          weight: TossFontWeight.semiBold,
        ),
        contentTextStyle: TossTextStyle.st9(color: colors.grey700),
      ),

      // Snackbar
      snackBarTheme: SnackBarThemeData(
        backgroundColor: TossColors.whiteOpacity100,
        contentTextStyle: TossTextStyle.st10(color: colors.grey900),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        behavior: SnackBarBehavior.floating,
      ),

      // Chip
      chipTheme: ChipThemeData(
        backgroundColor: colors.grey200,
        selectedColor: _withAlpha(primary, 0.25),
        labelStyle: TossTextStyle.st11(color: colors.grey700),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),

      // Tab Bar
      tabBarTheme: TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: colors.grey500,
        labelStyle: TossTextStyle.st10(weight: TossFontWeight.semiBold),
        unselectedLabelStyle: TossTextStyle.st10(),
        indicatorColor: primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
      ),

      // Navigation Bar
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.background,
        elevation: 0,
        indicatorColor: _withAlpha(primary, 0.25),
        labelTextStyle: WidgetStatePropertyAll(
          TossTextStyle.st13(weight: TossFontWeight.medium),
        ),
      ),

      // Switch
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TossColors.white;
          }
          return colors.grey500;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary;
          }
          return colors.grey300;
        }),
      ),

      // Checkbox
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary;
          }
          return Colors.transparent;
        }),
        checkColor: const WidgetStatePropertyAll(TossColors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
        side: BorderSide(color: colors.grey500, width: 2),
      ),

      // Radio
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary;
          }
          return colors.grey500;
        }),
      ),

      // Progress Indicator
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: colors.grey300,
        circularTrackColor: colors.grey300,
      ),

      // Slider
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: colors.grey300,
        thumbColor: primary,
        overlayColor: _withAlpha(primary, 0.12),
      ),

      // Extensions
      extensions: [
        TossThemeExtension.createDark(primaryColor: primaryColor),
      ],
    );
  }

  // ============================================
  // Text Theme Builder
  // ============================================

  /// TossTextStyle을 Material TextTheme으로 매핑
  static TextTheme _buildTextTheme(TossAdaptiveColors colors) {
    return TextTheme(
      // Display styles (t1, t2)
      displayLarge: TossTextStyle.t1(color: colors.grey900),
      displayMedium: TossTextStyle.t2(color: colors.grey900),
      displaySmall: TossTextStyle.t3(color: colors.grey900),

      // Headline styles (t3, t4, t5)
      headlineLarge: TossTextStyle.t3(color: colors.grey900),
      headlineMedium: TossTextStyle.t4(color: colors.grey900),
      headlineSmall: TossTextStyle.t5(color: colors.grey900),

      // Title styles (t5, t6, t7)
      titleLarge: TossTextStyle.t5(
        color: colors.grey900,
        weight: TossFontWeight.semiBold,
      ),
      titleMedium: TossTextStyle.t6(
        color: colors.grey900,
        weight: TossFontWeight.semiBold,
      ),
      titleSmall: TossTextStyle.t7(
        color: colors.grey900,
        weight: TossFontWeight.semiBold,
      ),

      // Body styles (st9, st10)
      bodyLarge: TossTextStyle.st9(color: colors.grey900),
      bodyMedium: TossTextStyle.st10(color: colors.grey900),
      bodySmall: TossTextStyle.st11(color: colors.grey700),

      // Label styles (st11, st12, st13)
      labelLarge: TossTextStyle.st11(
        color: colors.grey900,
        weight: TossFontWeight.medium,
      ),
      labelMedium: TossTextStyle.st12(
        color: colors.grey700,
        weight: TossFontWeight.medium,
      ),
      labelSmall: TossTextStyle.st13(
        color: colors.grey600,
        weight: TossFontWeight.medium,
      ),
    );
  }
}
