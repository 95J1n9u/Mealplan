import 'package:material_ui/material_ui.dart';
import 'toss_colors.dart';

/// 의미론적 색상 (Semantic Colors)
///
/// 특정 UI 용도에 맞게 정의된 색상입니다.
/// 버튼, 뱃지, 상태 표시 등에 사용됩니다.
abstract final class TossSemanticColors {
  TossSemanticColors._();

  // ============================================
  // Primary (Blue)
  // ============================================
  static const Color primary = TossColors.blue500;
  static const Color primaryPressed = TossColors.blue600;
  static const Color primaryDisabled = TossColors.blue100;

  // ============================================
  // Danger (Red)
  // ============================================
  static const Color danger = TossColors.red500;
  static const Color dangerPressed = TossColors.red600;
  static const Color dangerDisabled = TossColors.red100;

  // ============================================
  // Success (Green)
  // ============================================
  static const Color success = TossColors.green500;
  static const Color successPressed = TossColors.green600;
  static const Color successDisabled = TossColors.green100;

  // ============================================
  // Warning (Yellow/Orange)
  // ============================================
  static const Color warning = TossColors.yellow500;
  static const Color warningPressed = TossColors.yellow600;
  static const Color warningDisabled = TossColors.yellow100;

  // ============================================
  // Info (Teal)
  // ============================================
  static const Color info = TossColors.teal500;
  static const Color infoPressed = TossColors.teal600;
  static const Color infoDisabled = TossColors.teal100;

  // ============================================
  // Text Colors
  // ============================================
  static const Color textPrimary = TossColors.grey900;
  static const Color textSecondary = TossColors.grey700;
  static const Color textTertiary = TossColors.grey600;
  static const Color textDisabled = TossColors.grey400;
  static const Color textPlaceholder = TossColors.grey500;

  // ============================================
  // Background Colors
  // ============================================
  static const Color backgroundPrimary = TossColors.white;
  static const Color backgroundSecondary = TossColors.grey50;
  static const Color backgroundTertiary = TossColors.grey100;

  // ============================================
  // Border Colors
  // ============================================
  static const Color borderDefault = TossColors.grey200;
  static const Color borderFocused = TossColors.blue500;
  static const Color borderError = TossColors.red500;
  static const Color borderDisabled = TossColors.grey100;

  // ============================================
  // Badge Colors (Light Theme)
  // ============================================
  static const Color blueBadgeBackground = Color(0x293182F6); // 16% opacity
  static const Color blueBadgeText = TossColors.blue700;

  static const Color tealBadgeBackground = Color(0x2918A5A5);
  static const Color tealBadgeText = TossColors.teal700;

  static const Color greenBadgeBackground = Color(0x2903B26C);
  static const Color greenBadgeText = TossColors.green700;

  static const Color redBadgeBackground = Color(0x29F04452);
  static const Color redBadgeText = TossColors.red700;

  static const Color yellowBadgeBackground = Color(0x29FFC342);
  static const Color yellowBadgeText = TossColors.yellow900;

  static const Color greyBadgeBackground = Color(0x294E5968);
  static const Color greyBadgeText = TossColors.grey700;

  // ============================================
  // Button Weak Background Colors
  // ============================================
  static const Color primaryWeakBackground = TossColors.blue50;
  static const Color dangerWeakBackground = TossColors.red50;
  static const Color darkWeakBackground = TossColors.grey100;

  static Color primaryWeakPressedBackground =
      TossColors.blue500.withValues(alpha: 0.26);
  static Color dangerWeakPressedBackground =
      TossColors.red500.withValues(alpha: 0.26);
  static Color darkWeakPressedBackground =
      TossColors.grey700.withValues(alpha: 0.26);

  // ============================================
  // Toast & Snackbar
  // ============================================
  static const Color toastBackground = TossColors.grey900;
  static const Color toastText = TossColors.white;
}
