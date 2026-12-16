import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../colors/toss_adaptive_colors.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 리스트 푸터 타입
enum TossListFooterType {
  /// 기본 (텍스트만)
  normal,

  /// 버튼 포함
  button,

  /// 링크 포함
  link,

  /// 정보 안내
  info,

  /// 더보기
  more,
}

/// 토스 스타일 리스트 푸터
///
/// 리스트 섹션의 하단에 표시되는 푸터 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// // 기본 푸터
/// TossListFooter(text: '총 5건')
///
/// // 더보기 버튼
/// TossListFooter.more(
///   text: '더보기',
///   onTap: () => loadMore(),
/// )
///
/// // 정보 안내
/// TossListFooter.info(
///   text: '최근 30일 내 거래내역만 표시됩니다',
/// )
///
/// // 링크
/// TossListFooter.link(
///   text: '전체 거래내역 보기',
///   onTap: () => navigateToHistory(),
/// )
/// ```
class TossListFooter extends StatelessWidget {
  const TossListFooter({
    super.key,
    required this.text,
    this.subtext,
    this.icon,
    this.type = TossListFooterType.normal,
    this.onTap,
    this.textStyle,
    this.padding,
    this.showDivider = false,
    this.centered = true,
  });

  /// 더보기 푸터
  factory TossListFooter.more({
    Key? key,
    String text = '더보기',
    required VoidCallback onTap,
    int? remainingCount,
    EdgeInsetsGeometry? padding,
  }) {
    return TossListFooter(
      key: key,
      text: remainingCount != null ? '$remainingCount개 더보기' : text,
      type: TossListFooterType.more,
      onTap: onTap,
      padding: padding,
    );
  }

  /// 정보 안내 푸터
  factory TossListFooter.info({
    Key? key,
    required String text,
    IconData? icon,
    EdgeInsetsGeometry? padding,
  }) {
    return TossListFooter(
      key: key,
      text: text,
      icon: icon ?? Icons.info_outline,
      type: TossListFooterType.info,
      padding: padding,
      centered: false,
    );
  }

  /// 링크 푸터
  factory TossListFooter.link({
    Key? key,
    required String text,
    required VoidCallback onTap,
    EdgeInsetsGeometry? padding,
  }) {
    return TossListFooter(
      key: key,
      text: text,
      type: TossListFooterType.link,
      onTap: onTap,
      padding: padding,
    );
  }

  /// 버튼 푸터
  factory TossListFooter.button({
    Key? key,
    required String text,
    required VoidCallback onTap,
    EdgeInsetsGeometry? padding,
  }) {
    return TossListFooter(
      key: key,
      text: text,
      type: TossListFooterType.button,
      onTap: onTap,
      padding: padding,
    );
  }

  /// 텍스트
  final String text;

  /// 서브텍스트
  final String? subtext;

  /// 아이콘
  final IconData? icon;

  /// 푸터 타입
  final TossListFooterType type;

  /// 탭 콜백
  final VoidCallback? onTap;

  /// 텍스트 스타일
  final TextStyle? textStyle;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 상단 구분선 표시
  final bool showDivider;

  /// 중앙 정렬
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    Widget content;

    switch (type) {
      case TossListFooterType.more:
        content = _buildMoreFooter(colors);
        break;
      case TossListFooterType.info:
        content = _buildInfoFooter(colors);
        break;
      case TossListFooterType.link:
        content = _buildLinkFooter(colors);
        break;
      case TossListFooterType.button:
        content = _buildButtonFooter(colors);
        break;
      default:
        content = _buildNormalFooter(colors);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showDivider)
          Divider(
            height: 1,
            thickness: 1,
            color: colors.grey100,
          ),
        content,
      ],
    );
  }

  Widget _buildNormalFooter(TossAdaptiveColors colors) {
    return Padding(
      padding: padding ??
          const EdgeInsets.symmetric(
            horizontal: TossSpacing.md,
            vertical: TossSpacing.sm,
          ),
      child: centered
          ? Center(
              child: Text(
                text,
                style: textStyle ?? TossTextStyle.caption(color: colors.grey500),
              ),
            )
          : Text(
              text,
              style: textStyle ?? TossTextStyle.caption(color: colors.grey500),
            ),
    );
  }

  Widget _buildMoreFooter(TossAdaptiveColors colors) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: padding ??
            const EdgeInsets.symmetric(
              horizontal: TossSpacing.md,
              vertical: TossSpacing.smMd,
            ),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: TossTextStyle.body(color: colors.grey600),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down,
                size: 20,
                color: colors.grey500,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoFooter(TossAdaptiveColors colors) {
    return Container(
      padding: padding ??
          const EdgeInsets.all(TossSpacing.md),
      color: colors.grey50,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 16,
              color: colors.grey500,
            ),
            const SizedBox(width: TossSpacing.xs),
          ],
          Expanded(
            child: Text(
              text,
              style: TossTextStyle.caption(color: colors.grey500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLinkFooter(TossAdaptiveColors colors) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: padding ??
            const EdgeInsets.symmetric(
              horizontal: TossSpacing.md,
              vertical: TossSpacing.smMd,
            ),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: TossTextStyle.body(color: colors.primary),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.arrow_forward,
                size: 16,
                color: colors.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildButtonFooter(TossAdaptiveColors colors) {
    return Padding(
      padding: padding ??
          const EdgeInsets.all(TossSpacing.md),
      child: SizedBox(
        width: double.infinity,
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            backgroundColor: colors.grey100,
            foregroundColor: colors.grey700,
            padding: const EdgeInsets.symmetric(vertical: TossSpacing.smMd),
            shape: RoundedRectangleBorder(
              borderRadius: TossRadius.borderMd,
            ),
          ),
          child: Text(
            text,
            style: TossTextStyle.body(
              color: colors.grey700,
              weight: TossFontWeight.medium,
            ),
          ),
        ),
      ),
    );
  }
}

/// 빈 상태 푸터
///
/// 리스트가 비어있을 때 표시하는 푸터입니다.
class TossEmptyFooter extends StatelessWidget {
  const TossEmptyFooter({
    super.key,
    required this.message,
    this.icon,
    this.actionText,
    this.onAction,
    this.padding,
  });

  /// 메시지
  final String message;

  /// 아이콘
  final IconData? icon;

  /// 액션 텍스트
  final String? actionText;

  /// 액션 콜백
  final VoidCallback? onAction;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Padding(
      padding: padding ??
          const EdgeInsets.symmetric(
            horizontal: TossSpacing.md,
            vertical: TossSpacing.xl,
          ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 48,
                color: colors.grey300,
              ),
              const SizedBox(height: TossSpacing.sm),
            ],
            Text(
              message,
              style: TossTextStyle.body(color: colors.grey500),
              textAlign: TextAlign.center,
            ),
            if (actionText != null && onAction != null) ...[
              const SizedBox(height: TossSpacing.md),
              TextButton(
                onPressed: onAction,
                child: Text(
                  actionText!,
                  style: TossTextStyle.body(color: colors.primary),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
