import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../colors/toss_adaptive_colors.dart';
import 'toss_spacing.dart';

/// 테이블 행 타입
enum TossTableRowType {
  /// 기본 (레이블-값)
  normal,

  /// 강조 (굵은 값)
  emphasized,

  /// 합계/총액
  total,

  /// 링크 (탭 가능)
  link,

  /// 복사 가능
  copyable,
}

/// 토스 스타일 테이블 행
///
/// 키-값 쌍 정보를 표시하는 테이블 행 컴포넌트입니다.
/// 거래 내역, 상세 정보, 설정 등에서 사용됩니다.
///
/// ## 사용 예시
///
/// ```dart
/// // 기본 테이블 행
/// TossTableRow(
///   label: '계좌번호',
///   value: '110-123-456789',
/// )
///
/// // 강조 행
/// TossTableRow.emphasized(
///   label: '총 결제금액',
///   value: '50,000원',
/// )
///
/// // 복사 가능 행
/// TossTableRow.copyable(
///   label: '계좌번호',
///   value: '110-123-456789',
/// )
///
/// // 링크 행
/// TossTableRow.link(
///   label: '이용약관',
///   value: '보기',
///   onTap: () => showTerms(),
/// )
/// ```
class TossTableRow extends StatelessWidget {
  const TossTableRow({
    super.key,
    required this.label,
    required this.value,
    this.type = TossTableRowType.normal,
    this.labelStyle,
    this.valueStyle,
    this.leading,
    this.trailing,
    this.onTap,
    this.padding,
    this.labelFlex = 1,
    this.valueFlex = 2,
  });

  /// 강조 스타일
  factory TossTableRow.emphasized({
    Key? key,
    required String label,
    required String value,
    TextStyle? labelStyle,
    TextStyle? valueStyle,
    Widget? leading,
    Widget? trailing,
    EdgeInsetsGeometry? padding,
  }) {
    return TossTableRow(
      key: key,
      label: label,
      value: value,
      type: TossTableRowType.emphasized,
      labelStyle: labelStyle,
      valueStyle: valueStyle,
      leading: leading,
      trailing: trailing,
      padding: padding,
    );
  }

  /// 합계/총액 스타일
  factory TossTableRow.total({
    Key? key,
    required String label,
    required String value,
    TextStyle? labelStyle,
    TextStyle? valueStyle,
    EdgeInsetsGeometry? padding,
  }) {
    return TossTableRow(
      key: key,
      label: label,
      value: value,
      type: TossTableRowType.total,
      labelStyle: labelStyle,
      valueStyle: valueStyle,
      padding: padding,
    );
  }

  /// 링크 스타일
  factory TossTableRow.link({
    Key? key,
    required String label,
    required String value,
    required VoidCallback onTap,
    Widget? trailing,
    EdgeInsetsGeometry? padding,
  }) {
    return TossTableRow(
      key: key,
      label: label,
      value: value,
      type: TossTableRowType.link,
      onTap: onTap,
      trailing: trailing,
      padding: padding,
    );
  }

  /// 복사 가능 스타일
  factory TossTableRow.copyable({
    Key? key,
    required String label,
    required String value,
    VoidCallback? onCopied,
    EdgeInsetsGeometry? padding,
  }) {
    return _CopyableTableRow(
      key: key,
      label: label,
      value: value,
      onCopied: onCopied,
      padding: padding,
    );
  }

  /// 레이블
  final String label;

  /// 값
  final String value;

  /// 행 타입
  final TossTableRowType type;

  /// 레이블 스타일
  final TextStyle? labelStyle;

  /// 값 스타일
  final TextStyle? valueStyle;

  /// 좌측 위젯
  final Widget? leading;

  /// 우측 위젯
  final Widget? trailing;

  /// 탭 콜백
  final VoidCallback? onTap;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 레이블 flex
  final int labelFlex;

  /// 값 flex
  final int valueFlex;

  TextStyle _getLabelStyle(TossAdaptiveColors colors) {
    if (labelStyle != null) return labelStyle!;

    switch (type) {
      case TossTableRowType.total:
        return TossTextStyle.body(
          color: colors.grey900,
          weight: TossFontWeight.semiBold,
        );
      default:
        return TossTextStyle.body(color: colors.grey500);
    }
  }

  TextStyle _getValueStyle(TossAdaptiveColors colors) {
    if (valueStyle != null) return valueStyle!;

    switch (type) {
      case TossTableRowType.emphasized:
        return TossTextStyle.body(
          color: colors.grey900,
          weight: TossFontWeight.semiBold,
        );
      case TossTableRowType.total:
        return TossTextStyle.t5(
          color: colors.primary,
          weight: TossFontWeight.bold,
        );
      case TossTableRowType.link:
        return TossTextStyle.body(color: colors.primary);
      default:
        return TossTextStyle.body(color: colors.grey900);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    final Widget row = Padding(
      padding: padding ??
          const EdgeInsets.symmetric(
            horizontal: TossSpacing.md,
            vertical: TossSpacing.smMd,
          ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: TossSpacing.sm),
          ],
          Expanded(
            flex: labelFlex,
            child: Text(
              label,
              style: _getLabelStyle(colors),
            ),
          ),
          const SizedBox(width: TossSpacing.sm),
          Expanded(
            flex: valueFlex,
            child: Text(
              value,
              style: _getValueStyle(colors),
              textAlign: TextAlign.end,
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: TossSpacing.xs),
            trailing!,
          ] else if (type == TossTableRowType.link) ...[
            const SizedBox(width: TossSpacing.xs),
            Icon(
              Icons.chevron_right,
              size: 20,
              color: colors.grey400,
            ),
          ],
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        child: row,
      );
    }

    return row;
  }
}

/// 복사 가능한 테이블 행
class _CopyableTableRow extends TossTableRow {
  const _CopyableTableRow({
    super.key,
    required super.label,
    required super.value,
    this.onCopied,
    super.padding,
  }) : super(type: TossTableRowType.copyable);

  final VoidCallback? onCopied;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: value));
        onCopied?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$label 복사됨'),
            duration: const Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      child: Padding(
        padding: padding ??
            const EdgeInsets.symmetric(
              horizontal: TossSpacing.md,
              vertical: TossSpacing.smMd,
            ),
        child: Row(
          children: [
            Expanded(
              flex: labelFlex,
              child: Text(
                label,
                style: TossTextStyle.body(color: colors.grey500),
              ),
            ),
            const SizedBox(width: TossSpacing.sm),
            Expanded(
              flex: valueFlex,
              child: Text(
                value,
                style: TossTextStyle.body(color: colors.grey900),
                textAlign: TextAlign.end,
              ),
            ),
            const SizedBox(width: TossSpacing.xs),
            Icon(
              Icons.copy_outlined,
              size: 18,
              color: colors.grey400,
            ),
          ],
        ),
      ),
    );
  }
}

/// 테이블 행 그룹
///
/// 여러 테이블 행을 그룹화하여 표시합니다.
class TossTableRowGroup extends StatelessWidget {
  const TossTableRowGroup({
    super.key,
    required this.children,
    this.title,
    this.showDivider = true,
    this.backgroundColor,
    this.borderRadius,
    this.margin,
  });

  /// 행 목록
  final List<Widget> children;

  /// 그룹 제목
  final String? title;

  /// 구분선 표시 여부
  final bool showDivider;

  /// 배경색
  final Color? backgroundColor;

  /// 모서리 둥글기
  final BorderRadius? borderRadius;

  /// 마진
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: backgroundColor ?? colors.background,
        borderRadius: borderRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(
                left: TossSpacing.md,
                right: TossSpacing.md,
                top: TossSpacing.md,
                bottom: TossSpacing.xs,
              ),
              child: Text(
                title!,
                style: TossTextStyle.caption(
                  color: colors.grey500,
                  weight: TossFontWeight.medium,
                ),
              ),
            ),
          ...List.generate(children.length * 2 - 1, (index) {
            if (index.isOdd && showDivider) {
              return Divider(
                height: 1,
                thickness: 1,
                color: colors.grey100,
                indent: TossSpacing.md,
                endIndent: TossSpacing.md,
              );
            }
            return children[index ~/ 2];
          }),
        ],
      ),
    );
  }
}
