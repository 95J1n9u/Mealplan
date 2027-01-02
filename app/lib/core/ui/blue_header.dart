import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import 'theme.dart';

/// 파란 머리 영역 위 진한 파랑 (칩, 고르지 않은 날짜 버튼)
const headerDeep = TossColors.blue700;

/// 탭 화면 맨 위 파란 머리. 상태 표시줄까지 파랗게 칠하고 흰 글씨를 써요.
class BlueHeader extends StatelessWidget {
  const BlueHeader({
    super.key,
    required this.title,
    this.chip,
    this.actions = const [],
    this.children = const [],
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 20),
    this.bottomRadius = 0,
  });

  final String title;
  final Widget? chip;
  final List<Widget> actions;
  final List<Widget> children;
  final EdgeInsets padding;
  final double bottomRadius;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(bottomRadius),
          ),
        ),
        padding: padding.copyWith(top: padding.top + top),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TossTextStyle.t3(
                              color: Colors.white,
                              weight: TossFontWeight.bold,
                            ),
                          ),
                        ),
                        if (chip != null) ...[const SizedBox(width: 8), chip!],
                      ],
                    ),
                  ),
                  ...actions,
                ],
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// 파란 머리 위 작은 칩 (진한 파랑 바탕, 흰 글씨)
class HeaderChip extends StatelessWidget {
  const HeaderChip(this.text, {super.key, this.icon, this.onTap});

  final String text;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TossTextStyle.st12(
              color: Colors.white,
              weight: TossFontWeight.semiBold,
            ),
          ),
        ],
      ),
    );
    return Material(
      color: headerDeep,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? body : InkWell(onTap: onTap, child: body),
    );
  }
}

/// 파란 머리 안 흰 칸 (숫자 하나와 설명)
class HeaderTile extends StatelessWidget {
  const HeaderTile({
    super.key,
    required this.label,
    required this.value,
    this.sub,
    this.progress,
    this.color = AppColors.primary,
  });

  final String label;
  final String value;
  final String? sub;
  final double? progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TossTextStyle.st12(color: AppColors.sub),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TossTextStyle.t5(
                color: AppColors.title,
                weight: TossFontWeight.bold,
              ),
            ),
          ),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(
              sub!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TossTextStyle.st13(color: AppColors.hint),
            ),
          ],
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress!.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: AppColors.fill,
                color: color,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 흰 칸 여러 개를 한 줄에 같은 너비로
class HeaderTiles extends StatelessWidget {
  const HeaderTiles({super.key, required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: tiles[i]),
          ],
        ],
      ),
    );
  }
}

/// 파란 머리 위 흰 아이콘 버튼
class HeaderIconButton extends StatelessWidget {
  const HeaderIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      color: Colors.white,
      disabledColor: Colors.white54,
      icon: Icon(icon),
    );
  }
}

/// 파란 머리 안에서 두 화면을 오가는 스위치 (냉장고 | 장보기, 내 기록 | 이야기)
class HeaderSwitch extends StatelessWidget {
  const HeaderSwitch({
    super.key,
    required this.labels,
    required this.index,
    required this.onPick,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: headerDeep,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final (i, text) in labels.indexed)
            Expanded(
              child: Semantics(
                selected: i == index,
                button: true,
                child: Material(
                  color: i == index ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onPick(i),
                    child: SizedBox(
                      height: 40,
                      child: Center(
                        child: Text(
                          text,
                          style: TossTextStyle.t6(
                            color: i == index
                                ? AppColors.primary
                                : Colors.white,
                            weight: TossFontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
