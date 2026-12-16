import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';

/// 토스 스타일 상단 바
///
/// 화면 상단의 네비게이션 바 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossTopBar(
///   title: '송금',
///   onBack: () => Navigator.pop(context),
/// )
///
/// TossTopBar.transparent(
///   title: '홈',
///   actions: [
///     TossTopBarAction(icon: Icons.notifications_outlined, onTap: () {}),
///   ],
/// )
/// ```
class TossTopBar extends StatelessWidget implements PreferredSizeWidget {
  const TossTopBar({
    super.key,
    this.title,
    this.titleWidget,
    this.leading,
    this.onBack,
    this.showBackButton = true,
    this.actions,
    this.backgroundColor,
    this.titleColor,
    this.iconColor,
    this.centerTitle = true,
    this.elevation = 0,
    this.bottom,
  });

  /// 투명 스타일
  factory TossTopBar.transparent({
    Key? key,
    String? title,
    Widget? titleWidget,
    Widget? leading,
    VoidCallback? onBack,
    bool showBackButton = true,
    List<TossTopBarAction>? actions,
    bool centerTitle = true,
    PreferredSizeWidget? bottom,
  }) {
    return TossTopBar(
      key: key,
      title: title,
      titleWidget: titleWidget,
      leading: leading,
      onBack: onBack,
      showBackButton: showBackButton,
      actions: actions,
      backgroundColor: Colors.transparent,
      centerTitle: centerTitle,
      elevation: 0,
      bottom: bottom,
    );
  }

  /// 검색 스타일
  factory TossTopBar.search({
    Key? key,
    required String hintText,
    required ValueChanged<String> onChanged,
    VoidCallback? onBack,
    VoidCallback? onClear,
    TextEditingController? controller,
    bool autofocus = true,
  }) {
    return _TossTopBarSearch(
      key: key,
      hintText: hintText,
      onChanged: onChanged,
      onBack: onBack,
      onClear: onClear,
      controller: controller,
      autofocus: autofocus,
    );
  }

  /// 큰 타이틀 스타일
  factory TossTopBar.large({
    Key? key,
    required String title,
    String? subtitle,
    VoidCallback? onBack,
    bool showBackButton = true,
    List<TossTopBarAction>? actions,
  }) {
    return _TossTopBarLarge(
      key: key,
      title: title,
      subtitle: subtitle,
      onBack: onBack,
      showBackButton: showBackButton,
      actions: actions,
    );
  }

  /// 탭 스타일
  factory TossTopBar.tabs({
    Key? key,
    required List<String> tabs,
    required int selectedIndex,
    required ValueChanged<int> onTabChanged,
    VoidCallback? onBack,
    bool showBackButton = false,
    List<TossTopBarAction>? actions,
  }) {
    return _TossTopBarTabs(
      key: key,
      tabs: tabs,
      selectedIndex: selectedIndex,
      onTabChanged: onTabChanged,
      onBack: onBack,
      showBackButton: showBackButton,
      actions: actions,
    );
  }

  /// 제목
  final String? title;

  /// 커스텀 제목 위젯
  final Widget? titleWidget;

  /// 좌측 위젯
  final Widget? leading;

  /// 뒤로가기 콜백
  final VoidCallback? onBack;

  /// 뒤로가기 버튼 표시
  final bool showBackButton;

  /// 우측 액션 버튼들
  final List<TossTopBarAction>? actions;

  /// 배경색
  final Color? backgroundColor;

  /// 제목 색상
  final Color? titleColor;

  /// 아이콘 색상
  final Color? iconColor;

  /// 제목 중앙 정렬
  final bool centerTitle;

  /// 그림자
  final double elevation;

  /// 하단 위젯
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize => Size.fromHeight(
        kToolbarHeight + (bottom?.preferredSize.height ?? 0),
      );

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final bgColor = backgroundColor ?? colors.background;
    final txtColor = titleColor ?? colors.grey900;
    final icnColor = iconColor ?? colors.grey900;

    return AppBar(
      backgroundColor: bgColor,
      elevation: elevation,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarBrightness: Theme.of(context).brightness,
        statusBarIconBrightness: Theme.of(context).brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
      ),
      leading: leading ??
          (showBackButton
              ? IconButton(
                  icon: Icon(Icons.arrow_back_ios, color: icnColor, size: 20),
                  onPressed: onBack ?? () => Navigator.maybePop(context),
                )
              : null),
      automaticallyImplyLeading: false,
      title: titleWidget ??
          (title != null
              ? Text(
                  title!,
                  style: TossTextStyle.t5(
                    color: txtColor,
                    weight: TossFontWeight.bold,
                  ),
                )
              : null),
      centerTitle: centerTitle,
      actions: actions?.map((action) => _buildAction(action, icnColor)).toList(),
      bottom: bottom,
    );
  }

  Widget _buildAction(TossTopBarAction action, Color defaultColor) {
    if (action.child != null) {
      return action.child!;
    }

    return IconButton(
      icon: action.badge != null
          ? Badge(
              label: Text(action.badge!),
              child: Icon(action.icon, color: action.color ?? defaultColor),
            )
          : Icon(action.icon, color: action.color ?? defaultColor),
      onPressed: action.onTap,
    );
  }
}

/// 검색 스타일 탑바
class _TossTopBarSearch extends TossTopBar {
  const _TossTopBarSearch({
    super.key,
    required this.hintText,
    required this.onChanged,
    super.onBack,
    this.onClear,
    this.controller,
    this.autofocus = true,
  });

  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;
  final TextEditingController? controller;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return AppBar(
      backgroundColor: colors.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios, color: colors.grey900, size: 20),
        onPressed: onBack ?? () => Navigator.maybePop(context),
      ),
      title: TextField(
        controller: controller,
        autofocus: autofocus,
        style: TossTextStyle.body(color: colors.grey900),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TossTextStyle.body(color: colors.grey400),
          border: InputBorder.none,
          contentPadding: EdgeInsets.zero,
        ),
        onChanged: onChanged,
      ),
      actions: [
        if (onClear != null)
          IconButton(
            icon: Icon(Icons.close, color: colors.grey400),
            onPressed: onClear,
          ),
      ],
    );
  }
}

/// 큰 타이틀 스타일 탑바
class _TossTopBarLarge extends TossTopBar {
  const _TossTopBarLarge({
    super.key,
    required String title,
    this.subtitle,
    super.onBack,
    super.showBackButton,
    super.actions,
  }) : super(title: title);

  final String? subtitle;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 48);

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return AppBar(
      backgroundColor: colors.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: kToolbarHeight + 48,
      leading: showBackButton
          ? IconButton(
              icon: Icon(Icons.arrow_back_ios, color: colors.grey900, size: 20),
              onPressed: onBack ?? () => Navigator.maybePop(context),
            )
          : null,
      automaticallyImplyLeading: false,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title!,
            style: TossTextStyle.t3(
              color: colors.grey900,
              weight: TossFontWeight.bold,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: TossTextStyle.body(color: colors.grey500),
            ),
          ],
        ],
      ),
      centerTitle: false,
      actions: actions?.map((action) {
        return IconButton(
          icon: Icon(action.icon, color: colors.grey900),
          onPressed: action.onTap,
        );
      }).toList(),
    );
  }
}

/// 탭 스타일 탑바
class _TossTopBarTabs extends TossTopBar {
  const _TossTopBarTabs({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onTabChanged,
    super.onBack,
    super.showBackButton,
    super.actions,
  });

  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTabChanged;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 48);

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return AppBar(
      backgroundColor: colors.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: showBackButton
          ? IconButton(
              icon: Icon(Icons.arrow_back_ios, color: colors.grey900, size: 20),
              onPressed: onBack ?? () => Navigator.maybePop(context),
            )
          : null,
      automaticallyImplyLeading: false,
      actions: actions?.map((action) {
        return IconButton(
          icon: Icon(action.icon, color: colors.grey900),
          onPressed: action.onTap,
        );
      }).toList(),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(48),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: TossSpacing.md),
          child: Row(
            children: tabs.asMap().entries.map((entry) {
              final index = entry.key;
              final tab = entry.value;
              final isSelected = index == selectedIndex;

              return GestureDetector(
                onTap: () => onTabChanged(index),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TossSpacing.md,
                    vertical: TossSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: isSelected ? colors.grey900 : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Text(
                    tab,
                    style: TossTextStyle.body(
                      color: isSelected ? colors.grey900 : colors.grey400,
                      weight: isSelected
                          ? TossFontWeight.bold
                          : TossFontWeight.medium,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

/// 상단 바 액션
class TossTopBarAction {
  const TossTopBarAction({
    this.icon,
    this.onTap,
    this.color,
    this.badge,
    this.child,
  });

  /// 아이콘
  final IconData? icon;

  /// 탭 콜백
  final VoidCallback? onTap;

  /// 색상
  final Color? color;

  /// 뱃지 텍스트
  final String? badge;

  /// 커스텀 위젯
  final Widget? child;
}

/// 슬리버 앱바
class TossSliverTopBar extends StatelessWidget {
  const TossSliverTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.expandedHeight = 120,
    this.onBack,
    this.showBackButton = true,
    this.actions,
    this.background,
    this.pinned = true,
    this.floating = false,
  });

  /// 제목
  final String title;

  /// 부제목
  final String? subtitle;

  /// 확장 높이
  final double expandedHeight;

  /// 뒤로가기 콜백
  final VoidCallback? onBack;

  /// 뒤로가기 버튼 표시
  final bool showBackButton;

  /// 액션 버튼들
  final List<TossTopBarAction>? actions;

  /// 배경 위젯
  final Widget? background;

  /// 고정 여부
  final bool pinned;

  /// 플로팅 여부
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return SliverAppBar(
      expandedHeight: expandedHeight,
      pinned: pinned,
      floating: floating,
      backgroundColor: colors.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: showBackButton
          ? IconButton(
              icon: Icon(Icons.arrow_back_ios, color: colors.grey900, size: 20),
              onPressed: onBack ?? () => Navigator.maybePop(context),
            )
          : null,
      automaticallyImplyLeading: false,
      actions: actions?.map((action) {
        return IconButton(
          icon: Icon(action.icon, color: colors.grey900),
          onPressed: action.onTap,
        );
      }).toList(),
      flexibleSpace: FlexibleSpaceBar(
        title: Text(
          title,
          style: TossTextStyle.t5(
            color: colors.grey900,
            weight: TossFontWeight.bold,
          ),
        ),
        centerTitle: false,
        titlePadding: const EdgeInsets.only(
          left: TossSpacing.md,
          bottom: TossSpacing.md,
        ),
        background: background,
      ),
    );
  }
}

/// 상단 안내 배너
class TossTopBanner extends StatelessWidget {
  const TossTopBanner({
    super.key,
    required this.message,
    this.icon,
    this.action,
    this.onActionTap,
    this.onClose,
    this.backgroundColor,
    this.textColor,
  });

  /// 메시지
  final String message;

  /// 아이콘
  final IconData? icon;

  /// 액션 텍스트
  final String? action;

  /// 액션 탭 콜백
  final VoidCallback? onActionTap;

  /// 닫기 콜백
  final VoidCallback? onClose;

  /// 배경색
  final Color? backgroundColor;

  /// 텍스트 색상
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final bgColor = backgroundColor ?? colors.primary;
    final txtColor = textColor ?? Colors.white;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: TossSpacing.md,
        vertical: TossSpacing.sm,
      ),
      color: bgColor,
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: txtColor),
              const SizedBox(width: TossSpacing.sm),
            ],
            Expanded(
              child: Text(
                message,
                style: TossTextStyle.caption(
                  color: txtColor,
                  weight: TossFontWeight.medium,
                ),
              ),
            ),
            if (action != null)
              GestureDetector(
                onTap: onActionTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: TossSpacing.sm),
                  child: Text(
                    action!,
                    style: TossTextStyle.caption(
                      color: txtColor,
                      weight: TossFontWeight.bold,
                    ).copyWith(decoration: TextDecoration.underline),
                  ),
                ),
              ),
            if (onClose != null)
              GestureDetector(
                onTap: onClose,
                child: Padding(
                  padding: const EdgeInsets.only(left: TossSpacing.sm),
                  child: Icon(Icons.close, size: 18, color: txtColor),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
