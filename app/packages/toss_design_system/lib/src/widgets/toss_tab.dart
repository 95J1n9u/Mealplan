import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../colors/toss_adaptive_colors.dart';
import '../animations/toss_duration.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';
import 'toss_badge.dart';

/// 탭 스타일
enum TossTabStyle {
  /// 기본 (언더라인)
  underlined,

  /// 필드 (배경)
  filled,

  /// 칩 스타일
  chip,
}

/// 토스 스타일 탭 바
///
/// 탭 네비게이션을 위한 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossTabBar(
///   tabs: ['전체', '입금', '출금', '이체'],
///   selectedIndex: _currentIndex,
///   onTap: (index) => setState(() => _currentIndex = index),
/// )
///
/// TossTabBar.scrollable(
///   tabs: ['카테고리1', '카테고리2', '카테고리3', ...],
///   selectedIndex: _currentIndex,
///   onTap: (index) => setState(() => _currentIndex = index),
/// )
/// ```
class TossTabBar extends StatelessWidget {
  const TossTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onTap,
    this.icons,
    this.badges,
    this.style = TossTabStyle.underlined,
    this.isScrollable = false,
    this.height = 48,
    this.padding,
    this.backgroundColor,
    this.indicatorColor,
    this.showDivider = true,
  });

  /// 스크롤 가능한 탭 바
  factory TossTabBar.scrollable({
    Key? key,
    required List<String> tabs,
    required int selectedIndex,
    required ValueChanged<int> onTap,
    List<IconData>? icons,
    List<int>? badges,
    TossTabStyle style = TossTabStyle.underlined,
    double height = 48,
    EdgeInsetsGeometry? padding,
    Color? backgroundColor,
    Color? indicatorColor,
    bool showDivider = true,
  }) {
    return TossTabBar(
      key: key,
      tabs: tabs,
      selectedIndex: selectedIndex,
      onTap: onTap,
      icons: icons,
      badges: badges,
      style: style,
      isScrollable: true,
      height: height,
      padding: padding,
      backgroundColor: backgroundColor,
      indicatorColor: indicatorColor,
      showDivider: showDivider,
    );
  }

  /// 칩 스타일 탭 바
  factory TossTabBar.chip({
    Key? key,
    required List<String> tabs,
    required int selectedIndex,
    required ValueChanged<int> onTap,
    List<int>? badges,
    double height = 40,
    EdgeInsetsGeometry? padding,
    Color? backgroundColor,
  }) {
    return TossTabBar(
      key: key,
      tabs: tabs,
      selectedIndex: selectedIndex,
      onTap: onTap,
      badges: badges,
      style: TossTabStyle.chip,
      isScrollable: true,
      height: height,
      padding: padding,
      backgroundColor: backgroundColor,
      showDivider: false,
    );
  }

  /// 탭 텍스트 목록
  final List<String> tabs;

  /// 선택된 인덱스
  final int selectedIndex;

  /// 탭 선택 콜백
  final ValueChanged<int> onTap;

  /// 탭 아이콘
  final List<IconData>? icons;

  /// 탭 배지 (숫자)
  final List<int>? badges;

  /// 탭 스타일
  final TossTabStyle style;

  /// 스크롤 가능 여부
  final bool isScrollable;

  /// 탭 바 높이
  final double height;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 배경색
  final Color? backgroundColor;

  /// 인디케이터 색상
  final Color? indicatorColor;

  /// 하단 구분선 표시
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    Widget tabBar;

    switch (style) {
      case TossTabStyle.filled:
        tabBar = _buildFilledTabBar(colors);
        break;
      case TossTabStyle.chip:
        tabBar = _buildChipTabBar(colors);
        break;
      default:
        tabBar = _buildUnderlinedTabBar(colors);
    }

    return Container(
      height: height,
      color: backgroundColor ?? colors.background,
      child: Column(
        children: [
          Expanded(child: tabBar),
          if (showDivider && style == TossTabStyle.underlined)
            Container(
              height: 1,
              color: colors.grey100,
            ),
        ],
      ),
    );
  }

  Widget _buildUnderlinedTabBar(TossAdaptiveColors colors) {
    final tabItems = List.generate(tabs.length, (index) {
      return _TossTab(
        label: tabs[index],
        icon: icons?[index],
        badge: badges?[index],
        isSelected: index == selectedIndex,
        style: style,
        indicatorColor: indicatorColor,
        onTap: () => onTap(index),
      );
    });

    if (isScrollable) {
      return ListView(
        scrollDirection: Axis.horizontal,
        padding: padding ?? const EdgeInsets.symmetric(horizontal: TossSpacing.md),
        children: tabItems,
      );
    }

    return Padding(
      padding: padding ?? EdgeInsets.zero,
      child: Row(
        children: tabItems.map((tab) => Expanded(child: tab)).toList(),
      ),
    );
  }

  Widget _buildFilledTabBar(TossAdaptiveColors colors) {
    final tabItems = List.generate(tabs.length, (index) {
      return _TossTab(
        label: tabs[index],
        icon: icons?[index],
        badge: badges?[index],
        isSelected: index == selectedIndex,
        style: style,
        indicatorColor: indicatorColor,
        onTap: () => onTap(index),
      );
    });

    if (isScrollable) {
      return ListView(
        scrollDirection: Axis.horizontal,
        padding: padding ?? const EdgeInsets.symmetric(horizontal: TossSpacing.md),
        children: tabItems,
      );
    }

    return Container(
      margin: padding ?? const EdgeInsets.symmetric(horizontal: TossSpacing.md),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.grey100,
        borderRadius: BorderRadius.circular(TossRadius.md),
      ),
      child: Row(
        children: tabItems.map((tab) => Expanded(child: tab)).toList(),
      ),
    );
  }

  Widget _buildChipTabBar(TossAdaptiveColors colors) {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: padding ?? const EdgeInsets.symmetric(horizontal: TossSpacing.md),
      itemCount: tabs.length,
      separatorBuilder: (_, __) => const SizedBox(width: TossSpacing.sm),
      itemBuilder: (context, index) {
        return _TossTab(
          label: tabs[index],
          badge: badges?[index],
          isSelected: index == selectedIndex,
          style: style,
          indicatorColor: indicatorColor,
          onTap: () => onTap(index),
        );
      },
    );
  }
}

/// 개별 탭 아이템
class _TossTab extends StatelessWidget {
  const _TossTab({
    required this.label,
    this.icon,
    this.badge,
    required this.isSelected,
    required this.style,
    this.indicatorColor,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final int? badge;
  final bool isSelected;
  final TossTabStyle style;
  final Color? indicatorColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    switch (style) {
      case TossTabStyle.filled:
        return _buildFilledTab(colors);
      case TossTabStyle.chip:
        return _buildChipTab(colors);
      default:
        return _buildUnderlinedTab(colors);
    }
  }

  Widget _buildUnderlinedTab(TossAdaptiveColors colors) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: TossSpacing.md),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected
                  ? (indicatorColor ?? colors.grey900)
                  : Colors.transparent,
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
                size: 18,
                color: isSelected ? colors.grey900 : colors.grey500,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TossTextStyle.body(
                color: isSelected ? colors.grey900 : colors.grey500,
                weight: isSelected ? TossFontWeight.semiBold : TossFontWeight.regular,
              ),
            ),
            if (badge != null && badge! > 0) ...[
              const SizedBox(width: 4),
              TossBadge(
                text: badge! > 99 ? '99+' : badge.toString(),
                type: TossBadgeType.danger,
                size: TossBadgeSize.small,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFilledTab(TossAdaptiveColors colors) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: TossDuration.fast,
        padding: const EdgeInsets.symmetric(
          horizontal: TossSpacing.md,
          vertical: TossSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: isSelected ? colors.floatBackground : Colors.transparent,
          borderRadius: BorderRadius.circular(TossRadius.sm),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: colors.grey900.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 18,
                color: isSelected ? colors.grey900 : colors.grey500,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TossTextStyle.body(
                color: isSelected ? colors.grey900 : colors.grey500,
                weight: isSelected ? TossFontWeight.semiBold : TossFontWeight.regular,
              ),
            ),
            if (badge != null && badge! > 0) ...[
              const SizedBox(width: 4),
              TossBadge(
                text: badge! > 99 ? '99+' : badge.toString(),
                type: TossBadgeType.danger,
                size: TossBadgeSize.small,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChipTab(TossAdaptiveColors colors) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: TossDuration.fast,
        padding: const EdgeInsets.symmetric(
          horizontal: TossSpacing.md,
          vertical: TossSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: isSelected ? colors.grey900 : colors.grey100,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TossTextStyle.caption(
                color: isSelected ? Colors.white : colors.grey700,
                weight: isSelected ? TossFontWeight.semiBold : TossFontWeight.regular,
              ),
            ),
            if (badge != null && badge! > 0) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : colors.red500,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badge! > 99 ? '99+' : badge.toString(),
                  style: TossTextStyle.hint(
                    color: isSelected ? colors.grey900 : Colors.white,
                    weight: TossFontWeight.semiBold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 탭 페이지 뷰
///
/// 탭과 함께 사용하는 페이지 뷰입니다.
class TossTabPageView extends StatefulWidget {
  const TossTabPageView({
    super.key,
    required this.tabs,
    required this.children,
    this.initialIndex = 0,
    this.onTabChanged,
    this.tabBarStyle = TossTabStyle.underlined,
    this.tabBarHeight = 48,
    this.physics,
  });

  /// 탭 텍스트 목록
  final List<String> tabs;

  /// 탭 페이지 목록
  final List<Widget> children;

  /// 초기 인덱스
  final int initialIndex;

  /// 탭 변경 콜백
  final ValueChanged<int>? onTabChanged;

  /// 탭 바 스타일
  final TossTabStyle tabBarStyle;

  /// 탭 바 높이
  final double tabBarHeight;

  /// 스크롤 물리
  final ScrollPhysics? physics;

  @override
  State<TossTabPageView> createState() => _TossTabPageViewState();
}

class _TossTabPageViewState extends State<TossTabPageView> {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onTabTap(int index) {
    setState(() => _currentIndex = index);
    _pageController.animateToPage(
      index,
      duration: TossDuration.normal,
      curve: Curves.easeInOut,
    );
    widget.onTabChanged?.call(index);
  }

  void _onPageChanged(int index) {
    setState(() => _currentIndex = index);
    widget.onTabChanged?.call(index);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TossTabBar(
          tabs: widget.tabs,
          selectedIndex: _currentIndex,
          onTap: _onTabTap,
          style: widget.tabBarStyle,
          height: widget.tabBarHeight,
        ),
        Expanded(
          child: PageView(
            controller: _pageController,
            onPageChanged: _onPageChanged,
            physics: widget.physics,
            children: widget.children,
          ),
        ),
      ],
    );
  }
}
