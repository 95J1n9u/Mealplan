import 'package:material_ui/material_ui.dart';

/// 토스 간격 상수
///
/// 토스 디자인 시스템의 표준 간격입니다.
/// 4의 배수 기반으로 구성되어 있습니다.
///
/// ```dart
/// Padding(padding: EdgeInsets.all(TossSpacing.md))
/// SizedBox(height: TossSpacing.lg)
/// ```
///
/// ## 기본 간격
/// - xs: 4px - 매우 작은 간격
/// - sm: 8px - 작은 간격
/// - md: 16px - 기본 간격
/// - lg: 24px - 큰 간격
/// - xl: 32px - 매우 큰 간격
abstract final class TossSpacing {
  TossSpacing._();

  // ============================================
  // Core Spacing (User Requirement)
  // ============================================

  /// 4px - 매우 작은 간격
  static const double xs = 4;

  /// 8px - 작은 간격
  static const double sm = 8;

  /// 12px
  static const double ms = 12;

  /// 16px - 기본 간격
  static const double md = 16;

  /// 24px - 큰 간격
  static const double lg = 24;

  /// 32px - 매우 큰 간격
  static const double xl = 32;

  // ============================================
  // Extended Spacing
  // ============================================

  /// 2px - 최소 간격
  static const double xxs = 2;

  /// 12px - 중소 간격
  static const double smMd = 12;

  /// 20px - 중대 간격
  static const double mdLg = 20;

  /// 40px - 섹션 간격
  static const double xxl = 40;

  /// 48px - 대형 섹션 간격
  static const double section = 48;

  /// 56px - 초대형 간격
  static const double sectionLg = 56;

  /// 64px - 최대 간격
  static const double huge = 64;

  // ============================================
  // Semantic Spacing
  // ============================================

  /// 카드 내부 패딩 (16px)
  static const double cardPadding = md;

  /// 리스트 아이템 패딩 (16px)
  static const double listItemPadding = md;

  /// 버튼 내부 패딩 - 가로 (24px)
  static const double buttonPaddingH = lg;

  /// 버튼 내부 패딩 - 세로 (16px)
  static const double buttonPaddingV = md;

  /// 페이지 가로 패딩 (20px)
  static const double pageHorizontal = mdLg;

  /// 페이지 상단 패딩 (16px)
  static const double pageTop = md;

  /// 페이지 하단 패딩 (24px)
  static const double pageBottom = lg;

  /// 인풋 필드 내부 패딩 (16px)
  static const double inputPadding = md;

  /// 아이콘과 텍스트 사이 간격 (8px)
  static const double iconTextGap = sm;

  /// 라벨과 값 사이 간격 (4px)
  static const double labelValueGap = xs;

  /// 섹션 사이 간격 (32px)
  static const double sectionGap = xl;

  /// 모달/바텀시트 패딩 (20px)
  static const double modalPadding = mdLg;

  // ============================================
  // Insets Presets
  // ============================================

  /// 카드 기본 Insets
  static const EdgeInsets cardInsets = EdgeInsets.all(md);

  /// 페이지 기본 Insets
  static const EdgeInsets pageInsets = EdgeInsets.symmetric(
    horizontal: mdLg,
    vertical: md,
  );

  /// 리스트 아이템 Insets
  static const EdgeInsets listItemInsets = EdgeInsets.symmetric(
    horizontal: mdLg,
    vertical: smMd,
  );

  /// 버튼 Insets
  static const EdgeInsets buttonInsets = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: md,
  );
}

/// EdgeInsets 확장
extension TossEdgeInsetsExtension on EdgeInsets {
  /// 가로 패딩만 추가
  EdgeInsets withHorizontal(double value) =>
      copyWith(left: value, right: value);

  /// 세로 패딩만 추가
  EdgeInsets withVertical(double value) =>
      copyWith(top: value, bottom: value);
}
