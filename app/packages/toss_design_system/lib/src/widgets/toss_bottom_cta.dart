import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';
import 'toss_button.dart';

/// 토스 스타일 하단 CTA
///
/// 화면 하단에 고정되는 액션 버튼 영역입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossBottomCTA(
///   label: '다음',
///   onPressed: () => nextStep(),
/// )
///
/// TossBottomCTA.withSubButton(
///   primaryLabel: '송금하기',
///   primaryOnPressed: () => transfer(),
///   secondaryLabel: '취소',
///   secondaryOnPressed: () => cancel(),
/// )
/// ```
class TossBottomCTA extends StatelessWidget {
  const TossBottomCTA({
    super.key,
    required this.label,
    required this.onPressed,
    this.enabled = true,
    this.loading = false,
    this.info,
    this.safeArea = true,
    this.backgroundColor,
    this.showDivider = true,
  });

  /// 보조 버튼이 있는 CTA
  factory TossBottomCTA.withSubButton({
    Key? key,
    required String primaryLabel,
    required VoidCallback? primaryOnPressed,
    required String secondaryLabel,
    required VoidCallback? secondaryOnPressed,
    bool primaryEnabled = true,
    bool secondaryEnabled = true,
    bool loading = false,
    String? info,
    bool safeArea = true,
  }) {
    return _TossBottomCTADouble(
      key: key,
      primaryLabel: primaryLabel,
      primaryOnPressed: primaryOnPressed,
      secondaryLabel: secondaryLabel,
      secondaryOnPressed: secondaryOnPressed,
      primaryEnabled: primaryEnabled,
      secondaryEnabled: secondaryEnabled,
      loading: loading,
      info: info,
      safeArea: safeArea,
    );
  }

  /// 가로 버튼 2개
  factory TossBottomCTA.horizontal({
    Key? key,
    required String primaryLabel,
    required VoidCallback? primaryOnPressed,
    required String secondaryLabel,
    required VoidCallback? secondaryOnPressed,
    bool primaryEnabled = true,
    bool loading = false,
    String? info,
    bool safeArea = true,
  }) {
    return _TossBottomCTAHorizontal(
      key: key,
      primaryLabel: primaryLabel,
      primaryOnPressed: primaryOnPressed,
      secondaryLabel: secondaryLabel,
      secondaryOnPressed: secondaryOnPressed,
      primaryEnabled: primaryEnabled,
      loading: loading,
      info: info,
      safeArea: safeArea,
    );
  }

  /// 텍스트 링크가 있는 CTA
  factory TossBottomCTA.withLink({
    Key? key,
    required String label,
    required VoidCallback? onPressed,
    required String linkText,
    required VoidCallback? onLinkPressed,
    bool enabled = true,
    bool loading = false,
    bool safeArea = true,
  }) {
    return _TossBottomCTAWithLink(
      key: key,
      label: label,
      onPressed: onPressed,
      linkText: linkText,
      onLinkPressed: onLinkPressed,
      enabled: enabled,
      loading: loading,
      safeArea: safeArea,
    );
  }

  /// 버튼 레이블
  final String label;

  /// 클릭 콜백
  final VoidCallback? onPressed;

  /// 활성화 여부
  final bool enabled;

  /// 로딩 상태
  final bool loading;

  /// 추가 정보 텍스트
  final String? info;

  /// SafeArea 적용 여부
  final bool safeArea;

  /// 배경색
  final Color? backgroundColor;

  /// 구분선 표시
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    Widget content = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(TossSpacing.md),
      decoration: BoxDecoration(
        color: backgroundColor ?? colors.background,
        border: showDivider
            ? Border(top: BorderSide(color: colors.grey100))
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (info != null) ...[
            Text(
              info!,
              style: TossTextStyle.caption(color: colors.grey500),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: TossSpacing.sm),
          ],
          SizedBox(
            width: double.infinity,
            height: 52,
            child: TossButton.primary(
              onPressed: enabled && !loading ? onPressed : null,
              isLoading: loading,
              isDisabled: !enabled,
              child: Text(label),
            ),
          ),
        ],
      ),
    );

    if (safeArea) {
      content = SafeArea(
        top: false,
        child: content,
      );
    }

    return content;
  }
}

/// 보조 버튼이 있는 CTA (세로)
class _TossBottomCTADouble extends TossBottomCTA {
  const _TossBottomCTADouble({
    super.key,
    required this.primaryLabel,
    required this.primaryOnPressed,
    required this.secondaryLabel,
    required this.secondaryOnPressed,
    this.primaryEnabled = true,
    this.secondaryEnabled = true,
    super.loading,
    super.info,
    super.safeArea,
  }) : super(label: '', onPressed: null);

  final String primaryLabel;
  final VoidCallback? primaryOnPressed;
  final String secondaryLabel;
  final VoidCallback? secondaryOnPressed;
  final bool primaryEnabled;
  final bool secondaryEnabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    Widget content = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(TossSpacing.md),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(top: BorderSide(color: colors.grey100)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (info != null) ...[
            Text(
              info!,
              style: TossTextStyle.caption(color: colors.grey500),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: TossSpacing.sm),
          ],
          SizedBox(
            width: double.infinity,
            height: 52,
            child: TossButton.primary(
              onPressed: primaryEnabled && !loading ? primaryOnPressed : null,
              isLoading: loading,
              isDisabled: !primaryEnabled,
              child: Text(primaryLabel),
            ),
          ),
          const SizedBox(height: TossSpacing.sm),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: TossButton.ghost(
              onPressed: secondaryEnabled ? secondaryOnPressed : null,
              isDisabled: !secondaryEnabled,
              child: Text(secondaryLabel),
            ),
          ),
        ],
      ),
    );

    if (safeArea) {
      content = SafeArea(top: false, child: content);
    }

    return content;
  }
}

/// 가로 버튼 2개 CTA
class _TossBottomCTAHorizontal extends TossBottomCTA {
  const _TossBottomCTAHorizontal({
    super.key,
    required this.primaryLabel,
    required this.primaryOnPressed,
    required this.secondaryLabel,
    required this.secondaryOnPressed,
    this.primaryEnabled = true,
    super.loading,
    super.info,
    super.safeArea,
  }) : super(label: '', onPressed: null);

  final String primaryLabel;
  final VoidCallback? primaryOnPressed;
  final String secondaryLabel;
  final VoidCallback? secondaryOnPressed;
  final bool primaryEnabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    Widget content = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(TossSpacing.md),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(top: BorderSide(color: colors.grey100)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (info != null) ...[
            Text(
              info!,
              style: TossTextStyle.caption(color: colors.grey500),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: TossSpacing.sm),
          ],
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: TossButton.secondary(
                    onPressed: secondaryOnPressed,
                    child: Text(secondaryLabel),
                  ),
                ),
              ),
              const SizedBox(width: TossSpacing.sm),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 52,
                  child: TossButton.primary(
                    onPressed: primaryEnabled && !loading ? primaryOnPressed : null,
                    isLoading: loading,
                    isDisabled: !primaryEnabled,
                    child: Text(primaryLabel),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (safeArea) {
      content = SafeArea(top: false, child: content);
    }

    return content;
  }
}

/// 링크가 있는 CTA
class _TossBottomCTAWithLink extends TossBottomCTA {
  const _TossBottomCTAWithLink({
    super.key,
    required super.label,
    required super.onPressed,
    required this.linkText,
    required this.onLinkPressed,
    super.enabled,
    super.loading,
    super.safeArea,
  });

  final String linkText;
  final VoidCallback? onLinkPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    Widget content = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(TossSpacing.md),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(top: BorderSide(color: colors.grey100)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 52,
            child: TossButton.primary(
              onPressed: enabled && !loading ? onPressed : null,
              isLoading: loading,
              isDisabled: !enabled,
              child: Text(label),
            ),
          ),
          const SizedBox(height: TossSpacing.md),
          GestureDetector(
            onTap: onLinkPressed,
            child: Text(
              linkText,
              style: TossTextStyle.body(
                color: colors.grey500,
              ).copyWith(decoration: TextDecoration.underline),
            ),
          ),
        ],
      ),
    );

    if (safeArea) {
      content = SafeArea(top: false, child: content);
    }

    return content;
  }
}

/// 플로팅 CTA (화면 위에 떠있는 스타일)
class TossFloatingCTA extends StatelessWidget {
  const TossFloatingCTA({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.enabled = true,
    this.loading = false,
    this.extended = true,
  });

  /// 버튼 레이블
  final String label;

  /// 클릭 콜백
  final VoidCallback? onPressed;

  /// 아이콘
  final IconData? icon;

  /// 활성화 여부
  final bool enabled;

  /// 로딩 상태
  final bool loading;

  /// 확장 상태
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      child: Material(
        color: enabled ? colors.primary : colors.grey300,
        borderRadius: BorderRadius.circular(28),
        elevation: 4,
        shadowColor: colors.primary.withValues(alpha: 0.3),
        child: InkWell(
          onTap: enabled && !loading ? onPressed : null,
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: extended ? TossSpacing.lg : TossSpacing.md,
              vertical: TossSpacing.md,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(Colors.white),
                    ),
                  )
                else if (icon != null)
                  Icon(icon, color: Colors.white, size: 20),
                if (extended && !loading) ...[
                  if (icon != null) const SizedBox(width: TossSpacing.sm),
                  Text(
                    label,
                    style: TossTextStyle.body(
                      color: Colors.white,
                      weight: TossFontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 키보드 위 CTA
class TossKeyboardCTA extends StatelessWidget {
  const TossKeyboardCTA({
    super.key,
    required this.label,
    required this.onPressed,
    this.enabled = true,
    this.loading = false,
  });

  /// 버튼 레이블
  final String label;

  /// 클릭 콜백
  final VoidCallback? onPressed;

  /// 활성화 여부
  final bool enabled;

  /// 로딩 상태
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: TossSpacing.md,
        vertical: TossSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.grey50,
        border: Border(top: BorderSide(color: colors.grey200)),
      ),
      child: SizedBox(
        width: double.infinity,
        height: 44,
        child: TossButton.primary(
          onPressed: enabled && !loading ? onPressed : null,
          isLoading: loading,
          isDisabled: !enabled,
          child: Text(label),
        ),
      ),
    );
  }
}
