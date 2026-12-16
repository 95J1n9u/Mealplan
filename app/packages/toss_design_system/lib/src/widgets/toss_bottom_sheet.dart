import 'package:material_ui/material_ui.dart';
import '../colors/toss_colors.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';
import 'toss_button.dart';
import 'toss_divider.dart';

/// 토스 스타일 바텀시트
///
/// ```dart
/// TossBottomSheet.show(
///   context,
///   child: YourContent(),
/// );
///
/// TossBottomSheet.showWithTitle(
///   context,
///   title: '옵션 선택',
///   child: YourContent(),
/// );
/// ```
class TossBottomSheet extends StatelessWidget {
  const TossBottomSheet({
    super.key,
    required this.child,
    this.title,
    this.showHandle = true,
    this.showCloseButton = false,
    this.padding,
    this.onClose,
  });

  final Widget child;
  final String? title;
  final bool showHandle;
  final bool showCloseButton;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onClose;

  /// 기본 바텀시트 표시
  static Future<T?> show<T>(
    BuildContext context, {
    required Widget child,
    bool isDismissible = true,
    bool enableDrag = true,
    bool showHandle = true,
    EdgeInsetsGeometry? padding,
  }) {
    final colors = context.tossColors;

    return showModalBottomSheet<T>(
      context: context,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: colors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(TossRadius.bottomSheet),
        ),
      ),
      builder: (context) => TossBottomSheet(
        showHandle: showHandle,
        padding: padding,
        child: child,
      ),
    );
  }

  /// 제목이 있는 바텀시트 표시
  static Future<T?> showWithTitle<T>(
    BuildContext context, {
    required String title,
    required Widget child,
    bool isDismissible = true,
    bool enableDrag = true,
    bool showCloseButton = true,
    EdgeInsetsGeometry? padding,
  }) {
    final colors = context.tossColors;

    return showModalBottomSheet<T>(
      context: context,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: colors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(TossRadius.bottomSheet),
        ),
      ),
      builder: (context) => TossBottomSheet(
        title: title,
        showHandle: true,
        showCloseButton: showCloseButton,
        padding: padding,
        onClose: () => Navigator.pop(context),
        child: child,
      ),
    );
  }

  /// 액션 시트 (옵션 목록) 표시
  static Future<T?> showActions<T>(
    BuildContext context, {
    String? title,
    required List<TossBottomSheetAction> actions,
    bool showCancel = true,
    String cancelText = '취소',
  }) {
    return show<T>(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Padding(
              padding: const EdgeInsets.all(TossSpacing.md),
              child: Text(
                title,
                style: TossTextStyle.t6(
                  color: TossColors.grey500,
                ),
              ),
            ),
            const TossDivider(),
          ],
          ...actions.map((action) => _ActionItem(action: action)),
          if (showCancel) ...[
            const TossDivider.thick(),
            _ActionItem(
              action: TossBottomSheetAction(
                label: cancelText,
                // _ActionItem 이 시트를 닫는다. 여기서 또 pop 하면 시트를 연 화면까지 닫힌다
                onTap: () {},
              ),
            ),
          ],
        ],
      ),
      padding: EdgeInsets.zero,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
          if (showHandle) ...[
            const SizedBox(height: TossSpacing.sm),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.grey300,
                borderRadius: TossRadius.borderFull,
              ),
            ),
          ],

          // Title bar
          if (title != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                TossSpacing.mdLg,
                TossSpacing.md,
                TossSpacing.mdLg,
                TossSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: TossTextStyle.t5(
                        color: colors.grey900,
                        weight: TossFontWeight.bold,
                      ),
                    ),
                  ),
                  if (showCloseButton)
                    GestureDetector(
                      onTap: onClose ?? () => Navigator.pop(context),
                      child: Icon(
                        Icons.close,
                        color: colors.grey500,
                        size: 24,
                      ),
                    ),
                ],
              ),
            ),
          ],

          // Content
          Flexible(
            child: SingleChildScrollView(
              padding: padding ??
                  const EdgeInsets.all(TossSpacing.mdLg),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// 바텀시트 액션 아이템
class TossBottomSheetAction {
  const TossBottomSheetAction({
    required this.label,
    required this.onTap,
    this.icon,
    this.color,
    this.isDestructive = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? color;
  final bool isDestructive;
}

class _ActionItem extends StatelessWidget {
  const _ActionItem({required this.action});

  final TossBottomSheetAction action;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final itemColor = action.isDestructive
        ? TossColors.red500
        : (action.color ?? colors.grey900);

    return InkWell(
      onTap: () {
        Navigator.pop(context);
        action.onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TossSpacing.mdLg,
          vertical: TossSpacing.md,
        ),
        child: Row(
          children: [
            if (action.icon != null) ...[
              Icon(action.icon, color: itemColor, size: 24),
              const SizedBox(width: TossSpacing.md),
            ],
            Expanded(
              child: Text(
                action.label,
                style: TossTextStyle.body(
                  color: itemColor,
                  weight: TossFontWeight.medium,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 바텀시트용 버튼 영역
class TossBottomSheetButtons extends StatelessWidget {
  const TossBottomSheetButtons({
    super.key,
    required this.primaryLabel,
    required this.onPrimaryTap,
    this.secondaryLabel,
    this.onSecondaryTap,
    this.isPrimaryDestructive = false,
  });

  final String primaryLabel;
  final VoidCallback onPrimaryTap;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryTap;
  final bool isPrimaryDestructive;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: TossSpacing.md),
      child: Row(
        children: [
          if (secondaryLabel != null) ...[
            Expanded(
              child: TossButton.secondary(
                onPressed: onSecondaryTap ?? () => Navigator.pop(context),
                child: Text(secondaryLabel!),
              ),
            ),
            const SizedBox(width: TossSpacing.sm),
          ],
          Expanded(
            flex: secondaryLabel != null ? 2 : 1,
            child: isPrimaryDestructive
                ? TossButton.danger(
                    onPressed: onPrimaryTap,
                    child: Text(primaryLabel),
                  )
                : TossButton.primary(
                    onPressed: onPrimaryTap,
                    child: Text(primaryLabel),
                  ),
          ),
        ],
      ),
    );
  }
}
