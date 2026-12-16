import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../colors/toss_adaptive_colors.dart';
import '../animations/toss_duration.dart';
import 'toss_radius.dart';

/// 세그먼트 컨트롤 크기
enum TossSegmentedControlSize {
  /// 작은 크기
  small,

  /// 기본 크기
  medium,

  /// 큰 크기
  large,
}

/// 세그먼트 컨트롤 스타일
enum TossSegmentedControlStyle {
  /// 기본 (배경 슬라이더)
  filled,

  /// 아웃라인
  outlined,

  /// 언더라인
  underlined,
}

/// 토스 스타일 세그먼트 컨트롤
///
/// 여러 옵션 중 하나를 선택하는 세그먼트 컨트롤 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossSegmentedControl<String>(
///   segments: ['전체', '입금', '출금'],
///   selected: selectedValue,
///   onChanged: (value) => setState(() => selectedValue = value),
/// )
///
/// TossSegmentedControl<int>.outlined(
///   segments: [0, 1, 2],
///   labels: ['1개월', '3개월', '6개월'],
///   selected: selectedPeriod,
///   onChanged: (value) => setState(() => selectedPeriod = value),
/// )
/// ```
class TossSegmentedControl<T> extends StatelessWidget {
  const TossSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.labels,
    this.icons,
    this.size = TossSegmentedControlSize.medium,
    this.style = TossSegmentedControlStyle.filled,
    this.expanded = true,
    this.enabled = true,
    this.padding,
  });

  /// 아웃라인 스타일
  factory TossSegmentedControl.outlined({
    Key? key,
    required List<T> segments,
    required T selected,
    required ValueChanged<T> onChanged,
    List<String>? labels,
    List<IconData>? icons,
    TossSegmentedControlSize size = TossSegmentedControlSize.medium,
    bool expanded = true,
    bool enabled = true,
    EdgeInsetsGeometry? padding,
  }) {
    return TossSegmentedControl<T>(
      key: key,
      segments: segments,
      selected: selected,
      onChanged: onChanged,
      labels: labels,
      icons: icons,
      size: size,
      style: TossSegmentedControlStyle.outlined,
      expanded: expanded,
      enabled: enabled,
      padding: padding,
    );
  }

  /// 언더라인 스타일
  factory TossSegmentedControl.underlined({
    Key? key,
    required List<T> segments,
    required T selected,
    required ValueChanged<T> onChanged,
    List<String>? labels,
    List<IconData>? icons,
    TossSegmentedControlSize size = TossSegmentedControlSize.medium,
    bool expanded = true,
    bool enabled = true,
    EdgeInsetsGeometry? padding,
  }) {
    return TossSegmentedControl<T>(
      key: key,
      segments: segments,
      selected: selected,
      onChanged: onChanged,
      labels: labels,
      icons: icons,
      size: size,
      style: TossSegmentedControlStyle.underlined,
      expanded: expanded,
      enabled: enabled,
      padding: padding,
    );
  }

  /// 세그먼트 값 목록
  final List<T> segments;

  /// 선택된 값
  final T selected;

  /// 변경 콜백
  final ValueChanged<T> onChanged;

  /// 레이블 (없으면 segments.toString() 사용)
  final List<String>? labels;

  /// 아이콘
  final List<IconData>? icons;

  /// 크기
  final TossSegmentedControlSize size;

  /// 스타일
  final TossSegmentedControlStyle style;

  /// 전체 너비 사용
  final bool expanded;

  /// 활성화 여부
  final bool enabled;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  double _getHeight() {
    switch (size) {
      case TossSegmentedControlSize.small:
        return 32;
      case TossSegmentedControlSize.medium:
        return 40;
      case TossSegmentedControlSize.large:
        return 48;
    }
  }

  EdgeInsets _getItemPadding() {
    switch (size) {
      case TossSegmentedControlSize.small:
        return const EdgeInsets.symmetric(horizontal: 12, vertical: 6);
      case TossSegmentedControlSize.medium:
        return const EdgeInsets.symmetric(horizontal: 16, vertical: 8);
      case TossSegmentedControlSize.large:
        return const EdgeInsets.symmetric(horizontal: 20, vertical: 10);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    switch (style) {
      case TossSegmentedControlStyle.filled:
        return _buildFilledControl(colors);
      case TossSegmentedControlStyle.outlined:
        return _buildOutlinedControl(colors);
      case TossSegmentedControlStyle.underlined:
        return _buildUnderlinedControl(colors);
    }
  }

  Widget _buildFilledControl(TossAdaptiveColors colors) {
    final selectedIndex = segments.indexOf(selected);

    return Container(
      height: _getHeight(),
      padding: padding ?? const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.grey100,
        borderRadius: TossRadius.borderMd,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemWidth = expanded
              ? (constraints.maxWidth - 8) / segments.length
              : null;

          return Stack(
            children: [
              // 슬라이더 배경
              AnimatedPositioned(
                duration: TossDuration.fast,
                curve: Curves.easeInOut,
                left: selectedIndex * (itemWidth ?? 80),
                top: 0,
                bottom: 0,
                width: itemWidth ?? 80,
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.floatBackground,
                    borderRadius: BorderRadius.circular(TossRadius.sm),
                    boxShadow: [
                      BoxShadow(
                        color: colors.grey900.withValues(alpha: 0.08),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
              // 세그먼트 버튼들
              Row(
                children: List.generate(segments.length, (index) {
                  final isSelected = segments[index] == selected;
                  final label = labels?[index] ?? segments[index].toString();

                  return expanded
                      ? Expanded(child: _buildSegmentItem(
                          colors, label, icons?[index], isSelected, index))
                      : _buildSegmentItem(
                          colors, label, icons?[index], isSelected, index);
                }),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildOutlinedControl(TossAdaptiveColors colors) {
    return Container(
      height: _getHeight(),
      padding: padding,
      decoration: BoxDecoration(
        border: Border.all(color: colors.grey200),
        borderRadius: TossRadius.borderMd,
      ),
      child: Row(
        children: List.generate(segments.length, (index) {
          final isSelected = segments[index] == selected;
          final label = labels?[index] ?? segments[index].toString();
          final isFirst = index == 0;
          final isLast = index == segments.length - 1;

          return expanded
              ? Expanded(
                  child: _buildOutlinedItem(
                    colors, label, icons?[index], isSelected, index,
                    isFirst: isFirst, isLast: isLast,
                  ),
                )
              : _buildOutlinedItem(
                  colors, label, icons?[index], isSelected, index,
                  isFirst: isFirst, isLast: isLast,
                );
        }),
      ),
    );
  }

  Widget _buildUnderlinedControl(TossAdaptiveColors colors) {
    return Container(
      height: _getHeight(),
      padding: padding,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.grey200, width: 1),
        ),
      ),
      child: Row(
        children: List.generate(segments.length, (index) {
          final isSelected = segments[index] == selected;
          final label = labels?[index] ?? segments[index].toString();

          return expanded
              ? Expanded(
                  child: _buildUnderlinedItem(
                    colors, label, icons?[index], isSelected, index,
                  ),
                )
              : _buildUnderlinedItem(
                  colors, label, icons?[index], isSelected, index,
                );
        }),
      ),
    );
  }

  Widget _buildSegmentItem(
    TossAdaptiveColors colors,
    String label,
    IconData? icon,
    bool isSelected,
    int index,
  ) {
    return GestureDetector(
      onTap: enabled ? () => onChanged(segments[index]) : null,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: _getItemPadding(),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: size == TossSegmentedControlSize.small ? 16 : 18,
                color: isSelected ? colors.grey900 : colors.grey500,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TossTextStyle.caption(
                color: isSelected ? colors.grey900 : colors.grey500,
                weight: isSelected ? TossFontWeight.semiBold : TossFontWeight.regular,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOutlinedItem(
    TossAdaptiveColors colors,
    String label,
    IconData? icon,
    bool isSelected,
    int index, {
    required bool isFirst,
    required bool isLast,
  }) {
    return GestureDetector(
      onTap: enabled ? () => onChanged(segments[index]) : null,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: TossDuration.fast,
        padding: _getItemPadding(),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? colors.primary : Colors.transparent,
          borderRadius: BorderRadius.horizontal(
            left: isFirst ? const Radius.circular(TossRadius.sm) : Radius.zero,
            right: isLast ? const Radius.circular(TossRadius.sm) : Radius.zero,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: size == TossSegmentedControlSize.small ? 16 : 18,
                color: isSelected ? Colors.white : colors.grey700,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TossTextStyle.caption(
                color: isSelected ? Colors.white : colors.grey700,
                weight: isSelected ? TossFontWeight.semiBold : TossFontWeight.regular,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnderlinedItem(
    TossAdaptiveColors colors,
    String label,
    IconData? icon,
    bool isSelected,
    int index,
  ) {
    return GestureDetector(
      onTap: enabled ? () => onChanged(segments[index]) : null,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: _getItemPadding(),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? colors.primary : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: size == TossSegmentedControlSize.small ? 16 : 18,
                color: isSelected ? colors.primary : colors.grey500,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TossTextStyle.caption(
                color: isSelected ? colors.primary : colors.grey500,
                weight: isSelected ? TossFontWeight.semiBold : TossFontWeight.regular,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
