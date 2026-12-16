import 'package:material_ui/material_ui.dart';

/// 토스 모서리 반경 상수
///
/// 토스 디자인 시스템의 표준 모서리 반경입니다.
///
/// ```dart
/// Container(
///   decoration: BoxDecoration(
///     borderRadius: TossRadius.md,
///   ),
/// )
/// ```
abstract final class TossRadius {
  TossRadius._();

  // ============================================
  // Size Values
  // ============================================

  /// 0px - 직각
  static const double none = 0;

  /// 4px - 매우 작은 반경
  static const double xs = 4;

  /// 8px - 작은 반경
  static const double sm = 8;

  /// 12px - 기본 반경
  static const double md = 12;

  /// 16px - 큰 반경
  static const double lg = 16;

  /// 20px - 매우 큰 반경
  static const double xl = 20;

  /// 24px - 초대형 반경
  static const double xxl = 24;

  /// 9999px - 완전한 원형 (pill shape)
  static const double full = 9999;

  // ============================================
  // BorderRadius Presets
  // ============================================

  /// BorderRadius - 없음
  static BorderRadius get borderNone => BorderRadius.circular(none);

  /// BorderRadius - 4px
  static BorderRadius get borderXs => BorderRadius.circular(xs);

  /// BorderRadius - 8px
  static BorderRadius get borderSm => BorderRadius.circular(sm);

  /// BorderRadius - 12px (기본)
  static BorderRadius get borderMd => BorderRadius.circular(md);

  /// BorderRadius - 16px
  static BorderRadius get borderLg => BorderRadius.circular(lg);

  /// BorderRadius - 20px
  static BorderRadius get borderXl => BorderRadius.circular(xl);

  /// BorderRadius - 24px
  static BorderRadius get borderXxl => BorderRadius.circular(xxl);

  /// BorderRadius - 원형
  static BorderRadius get borderFull => BorderRadius.circular(full);

  // ============================================
  // Semantic Presets
  // ============================================

  /// 버튼 반경 (12px)
  static const double button = 12;

  /// 카드 반경 (16px)
  static const double card = 16;

  /// 바텀시트 반경 (20px)
  static const double bottomSheet = 20;

  /// 다이얼로그 반경 (20px)
  static const double dialog = 20;

  /// 인풋 필드 반경 (12px)
  static const double input = 12;

  /// 칩/뱃지 반경 (20px)
  static const double chip = 20;

  /// 토스트 반경 (12px)
  static const double toast = 12;

  /// 아바타 반경 (원형)
  static const double avatar = full;

  /// 썸네일 반경 (8px)
  static const double thumbnail = 8;

  // ============================================
  // Utility Methods
  // ============================================

  /// 커스텀 BorderRadius 생성
  static BorderRadius circular(double radius) => BorderRadius.circular(radius);

  /// 상단만 둥근 BorderRadius (바텀시트용)
  static BorderRadius topOnly(double radius) => BorderRadius.vertical(
        top: Radius.circular(radius),
      );

  /// 하단만 둥근 BorderRadius
  static BorderRadius bottomOnly(double radius) => BorderRadius.vertical(
        bottom: Radius.circular(radius),
      );

  /// 왼쪽만 둥근 BorderRadius
  static BorderRadius leftOnly(double radius) => BorderRadius.horizontal(
        left: Radius.circular(radius),
      );

  /// 오른쪽만 둥근 BorderRadius
  static BorderRadius rightOnly(double radius) => BorderRadius.horizontal(
        right: Radius.circular(radius),
      );
}
