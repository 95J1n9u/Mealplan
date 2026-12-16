import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

/// 앱 색: 토스 디자인 시스템 팔레트에서 골라 써요.
/// 강조색은 파랑 하나(primary)만 쓰고, 빨강은 지우기·경고에만 써요.
class AppColors {
  static const primary = TossColors.blue500;
  static const primaryWeak = TossColors.blue50;

  /// 목록 화면 배경. 흰 카드를 올려 묶음을 나눠요.
  static const page = TossColors.grey100;

  /// 폼·소개 화면 배경, 카드
  static const surface = TossColors.white;

  static const title = TossColors.grey900;
  static const body = TossColors.grey800;
  static const sub = TossColors.grey600;
  static const hint = TossColors.grey500;
  static const line = TossColors.grey200;
  static const fill = TossColors.grey100;

  static const danger = TossColors.red500;
  static const success = TossColors.green500;
  static const warning = TossColors.orange500;
}

/// 탄단지 색: 화면 어디서나 같은 색을 써요.
class MacroColors {
  static const protein = TossColors.blue500;
  static const carb = TossColors.orange400;
  static const fat = TossColors.teal500;
  static const kcal = TossColors.grey800;
}

ThemeData appTheme() {
  final base = TossTheme.light(primaryColor: AppColors.primary);
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.surface,
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleSpacing: 20,
      titleTextStyle: TossTextStyle.t5(
        color: AppColors.title,
        weight: TossFontWeight.bold,
      ),
    ),
    cardTheme: const CardThemeData(
      elevation: 0,
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: TossColors.blue100,
        disabledForegroundColor: Colors.white,
        minimumSize: const Size.fromHeight(56),
        elevation: 0,
        shape: buttonShape,
        textStyle: TossTextStyle.t5(weight: TossFontWeight.semiBold),
      ),
    ),
    // 보조 버튼: 회색 바탕, 테두리 없음 (토스 weak 버튼)
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.fill,
        foregroundColor: TossColors.grey700,
        disabledForegroundColor: TossColors.grey400,
        minimumSize: const Size.fromHeight(52),
        side: BorderSide.none,
        elevation: 0,
        shape: buttonShape,
        textStyle: TossTextStyle.t6(weight: TossFontWeight.semiBold),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: TossTextStyle.t6(weight: TossFontWeight.semiBold),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: AppColors.surface,
        foregroundColor: TossColors.grey600,
        selectedBackgroundColor: AppColors.primaryWeak,
        selectedForegroundColor: AppColors.primary,
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: TossTextStyle.st10(weight: TossFontWeight.semiBold),
        minimumSize: const Size(0, 44),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.fill,
      selectedColor: AppColors.primaryWeak,
      disabledColor: AppColors.fill,
      checkmarkColor: AppColors.primary,
      side: BorderSide.none,
      labelStyle: TossTextStyle.st10(
        color: TossColors.grey700,
        weight: TossFontWeight.medium,
      ),
      secondaryLabelStyle: TossTextStyle.st10(
        color: AppColors.primary,
        weight: TossFontWeight.semiBold,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      showCheckmark: false,
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      fillColor: AppColors.fill,
      isDense: true,
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      minVerticalPadding: 12,
      iconColor: TossColors.grey500,
      titleTextStyle: TossTextStyle.t6(
        color: AppColors.title,
        weight: TossFontWeight.medium,
      ),
      subtitleTextStyle: TossTextStyle.st11(color: AppColors.sub),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.fill,
      thickness: 1,
      space: 1,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      elevation: 0,
      height: 64,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 24,
          color: s.contains(WidgetState.selected)
              ? AppColors.title
              : TossColors.grey400,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TossTextStyle.st13(
          color: s.contains(WidgetState.selected)
              ? AppColors.title
              : TossColors.grey500,
          weight: TossFontWeight.medium,
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: AppColors.title,
      unselectedLabelColor: TossColors.grey500,
      labelStyle: TossTextStyle.t6(weight: TossFontWeight.bold),
      unselectedLabelStyle: TossTextStyle.t6(weight: TossFontWeight.medium),
      indicatorColor: AppColors.title,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: AppColors.fill,
      tabAlignment: TabAlignment.start,
      labelPadding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: TossColors.grey800,
      contentTextStyle: TossTextStyle.st10(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
    ),
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TossTextStyle.t4(
        color: AppColors.title,
        weight: TossFontWeight.bold,
      ),
      contentTextStyle: TossTextStyle.t6(color: TossColors.grey700),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: TossColors.grey300,
      dragHandleSize: const Size(36, 4),
    ),
  );
}
