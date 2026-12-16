import 'package:material_ui/material_ui.dart';
import 'toss_spacing.dart';

/// Gap 위젯
///
/// SizedBox의 래퍼로, 토스 간격 시스템을 쉽게 사용할 수 있습니다.
/// Row나 Column 내에서 간격을 추가할 때 사용합니다.
///
/// ```dart
/// Column(
///   children: [
///     Text('첫 번째'),
///     Gap.md,  // 16px
///     Text('두 번째'),
///     Gap.lg,  // 24px
///     Text('세 번째'),
///   ],
/// )
///
/// // 수직/수평 명시적 지정
/// Row(
///   children: [
///     Icon(Icons.star),
///     Gap.horizontal(8),
///     Text('별'),
///   ],
/// )
/// ```
class Gap extends StatelessWidget {
  /// 커스텀 크기의 Gap
  const Gap(this.size, {super.key});

  /// 수직 간격 (Column에서 사용)
  const factory Gap.vertical(double height) = _VerticalGap;

  /// 수평 간격 (Row에서 사용)
  const factory Gap.horizontal(double width) = _HorizontalGap;

  /// Gap 크기
  final double size;

  // ============================================
  // Core Presets (User Requirement)
  // ============================================

  /// 4px
  static const Widget xs = Gap(TossSpacing.xs);

  /// 8px
  static const Widget sm = Gap(TossSpacing.sm);

  /// 16px
  static const Widget md = Gap(TossSpacing.md);

  /// 24px
  static const Widget lg = Gap(TossSpacing.lg);

  /// 32px
  static const Widget xl = Gap(TossSpacing.xl);

  // ============================================
  // Extended Presets
  // ============================================

  /// 2px
  static const Widget xxs = Gap(TossSpacing.xxs);

  /// 12px
  static const Widget smMd = Gap(TossSpacing.smMd);

  /// 20px
  static const Widget mdLg = Gap(TossSpacing.mdLg);

  /// 40px
  static const Widget xxl = Gap(TossSpacing.xxl);

  /// 48px
  static const Widget section = Gap(TossSpacing.section);

  /// 56px
  static const Widget sectionLg = Gap(TossSpacing.sectionLg);

  // ============================================
  // Utility
  // ============================================

  /// Expanded Gap (남은 공간 차지)
  static Widget get expand => const Spacer();

  /// 유연한 간격 (최소 간격 보장)
  static Widget flexible({double minSize = 0}) => Flexible(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minSize, minWidth: minSize),
          child: const SizedBox.expand(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Flex 방향에 따라 자동으로 width/height 결정
    return SizedBox.square(dimension: size);
  }
}

/// 수직 간격 전용 Gap
class _VerticalGap extends Gap {
  const _VerticalGap(super.size);

  @override
  Widget build(BuildContext context) {
    return SizedBox(height: size);
  }
}

/// 수평 간격 전용 Gap
class _HorizontalGap extends Gap {
  const _HorizontalGap(super.size);

  @override
  Widget build(BuildContext context) {
    return SizedBox(width: size);
  }
}

/// Sliver용 Gap
class SliverGap extends StatelessWidget {
  const SliverGap(this.height, {super.key});

  final double height;

  /// 8px
  static const Widget sm = SliverGap(TossSpacing.sm);

  /// 16px
  static const Widget md = SliverGap(TossSpacing.md);

  /// 24px
  static const Widget lg = SliverGap(TossSpacing.lg);

  /// 32px
  static const Widget xl = SliverGap(TossSpacing.xl);

  /// 48px
  static const Widget section = SliverGap(TossSpacing.section);

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: SizedBox(height: height),
    );
  }
}

/// 수직 Gap 프리셋 (Column에서 사용)
abstract final class VGap {
  VGap._();

  /// 4px
  static const Widget xs = Gap.vertical(TossSpacing.xs);

  /// 8px
  static const Widget sm = Gap.vertical(TossSpacing.sm);

  /// 16px
  static const Widget md = Gap.vertical(TossSpacing.md);

  /// 24px
  static const Widget lg = Gap.vertical(TossSpacing.lg);

  /// 32px
  static const Widget xl = Gap.vertical(TossSpacing.xl);
}

/// 수평 Gap 프리셋 (Row에서 사용)
abstract final class HGap {
  HGap._();

  /// 4px
  static const Widget xs = Gap.horizontal(TossSpacing.xs);

  /// 8px
  static const Widget sm = Gap.horizontal(TossSpacing.sm);

  /// 16px
  static const Widget md = Gap.horizontal(TossSpacing.md);

  /// 24px
  static const Widget lg = Gap.horizontal(TossSpacing.lg);

  /// 32px
  static const Widget xl = Gap.horizontal(TossSpacing.xl);
}
