import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 토스 스타일 하단 정보
///
/// 화면 하단에 표시되는 추가 정보, 안내문구 등을 위한 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossBottomInfo(
///   items: [
///     '서비스 이용약관',
///     '개인정보 처리방침',
///   ],
/// )
///
/// TossBottomInfo.disclaimer(
///   text: '투자는 원금 손실의 위험이 있습니다.',
/// )
/// ```
class TossBottomInfo extends StatelessWidget {
  const TossBottomInfo({
    super.key,
    required this.items,
    this.title,
    this.icon,
    this.onItemTap,
    this.padding,
    this.backgroundColor,
  });

  /// 면책조항
  factory TossBottomInfo.disclaimer({
    Key? key,
    required String text,
    IconData? icon,
    EdgeInsetsGeometry? padding,
  }) {
    return _TossBottomInfoDisclaimer(
      key: key,
      text: text,
      icon: icon,
      padding: padding,
    );
  }

  /// 안내사항 목록
  factory TossBottomInfo.notice({
    Key? key,
    required List<String> items,
    String? title,
    EdgeInsetsGeometry? padding,
  }) {
    return _TossBottomInfoNotice(
      key: key,
      items: items,
      title: title,
      padding: padding,
    );
  }

  /// 링크 목록
  factory TossBottomInfo.links({
    Key? key,
    required List<TossBottomInfoLink> links,
    EdgeInsetsGeometry? padding,
  }) {
    return _TossBottomInfoLinks(
      key: key,
      links: links,
      padding: padding,
    );
  }

  /// 회사 정보
  factory TossBottomInfo.company({
    Key? key,
    required String companyName,
    required List<String> info,
    String? copyright,
    EdgeInsetsGeometry? padding,
  }) {
    return _TossBottomInfoCompany(
      key: key,
      companyName: companyName,
      info: info,
      copyright: copyright,
      padding: padding,
    );
  }

  /// 정보 항목들
  final List<String> items;

  /// 제목
  final String? title;

  /// 아이콘
  final IconData? icon;

  /// 항목 탭 콜백
  final void Function(int index)? onItemTap;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 배경색
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(TossSpacing.lg),
      color: backgroundColor ?? colors.grey50,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: colors.grey500),
                  const SizedBox(width: TossSpacing.xs),
                ],
                Text(
                  title!,
                  style: TossTextStyle.caption(
                    color: colors.grey600,
                    weight: TossFontWeight.medium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: TossSpacing.sm),
          ],
          ...items.asMap().entries.map((entry) {
            final index = entry.key;
            final item = entry.value;

            return Padding(
              padding: EdgeInsets.only(
                bottom: index < items.length - 1 ? TossSpacing.xs : 0,
              ),
              child: GestureDetector(
                onTap: onItemTap != null ? () => onItemTap!(index) : null,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '•',
                      style: TossTextStyle.caption(color: colors.grey400),
                    ),
                    const SizedBox(width: TossSpacing.xs),
                    Expanded(
                      child: Text(
                        item,
                        style: TossTextStyle.caption(
                          color: onItemTap != null
                              ? colors.grey600
                              : colors.grey500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// 면책조항
class _TossBottomInfoDisclaimer extends TossBottomInfo {
  const _TossBottomInfoDisclaimer({
    super.key,
    required this.text,
    super.icon,
    super.padding,
  }) : super(items: const []);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(TossSpacing.lg),
      color: colors.grey50,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon ?? Icons.info_outline,
            size: 16,
            color: colors.grey400,
          ),
          const SizedBox(width: TossSpacing.sm),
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
}

/// 안내사항 목록
class _TossBottomInfoNotice extends TossBottomInfo {
  const _TossBottomInfoNotice({
    super.key,
    required super.items,
    super.title,
    super.padding,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(TossSpacing.lg),
      decoration: BoxDecoration(
        color: colors.grey50,
        borderRadius: TossRadius.borderMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: TossTextStyle.caption(
                color: colors.grey700,
                weight: TossFontWeight.bold,
              ),
            ),
            const SizedBox(height: TossSpacing.sm),
          ],
          ...items.asMap().entries.map((entry) {
            final index = entry.key;
            final item = entry.value;

            return Padding(
              padding: EdgeInsets.only(
                bottom: index < items.length - 1 ? TossSpacing.xs : 0,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 4,
                    height: 4,
                    margin: const EdgeInsets.only(top: 6),
                    decoration: BoxDecoration(
                      color: colors.grey400,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: TossSpacing.sm),
                  Expanded(
                    child: Text(
                      item,
                      style: TossTextStyle.caption(color: colors.grey600),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// 링크 목록
class _TossBottomInfoLinks extends TossBottomInfo {
  const _TossBottomInfoLinks({
    super.key,
    required this.links,
    super.padding,
  }) : super(items: const []);

  final List<TossBottomInfoLink> links;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(TossSpacing.lg),
      color: colors.grey50,
      child: Wrap(
        spacing: TossSpacing.md,
        runSpacing: TossSpacing.sm,
        children: links.map((link) {
          return GestureDetector(
            onTap: link.onTap,
            child: Text(
              link.text,
              style: TossTextStyle.caption(
                color: colors.grey600,
                weight: link.isBold ? TossFontWeight.bold : TossFontWeight.regular,
              ).copyWith(
                decoration: TextDecoration.underline,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// 회사 정보
class _TossBottomInfoCompany extends TossBottomInfo {
  const _TossBottomInfoCompany({
    super.key,
    required this.companyName,
    required this.info,
    this.copyright,
    super.padding,
  }) : super(items: const []);

  final String companyName;
  final List<String> info;
  final String? copyright;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(TossSpacing.lg),
      color: colors.grey50,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            companyName,
            style: TossTextStyle.caption(
              color: colors.grey700,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: TossSpacing.sm),
          ...info.map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  item,
                  style: TossTextStyle.caption(color: colors.grey500),
                ),
              )),
          if (copyright != null) ...[
            const SizedBox(height: TossSpacing.md),
            Text(
              copyright!,
              style: TossTextStyle.caption(color: colors.grey400),
            ),
          ],
        ],
      ),
    );
  }
}

/// 하단 정보 링크
class TossBottomInfoLink {
  const TossBottomInfoLink({
    required this.text,
    required this.onTap,
    this.isBold = false,
  });

  /// 텍스트
  final String text;

  /// 탭 콜백
  final VoidCallback onTap;

  /// 볼드 여부
  final bool isBold;
}

/// 하단 고정 정보 바
class TossBottomInfoBar extends StatelessWidget {
  const TossBottomInfoBar({
    super.key,
    required this.text,
    this.icon,
    this.action,
    this.onActionTap,
    this.backgroundColor,
  });

  /// 텍스트
  final String text;

  /// 아이콘
  final IconData? icon;

  /// 액션 텍스트
  final String? action;

  /// 액션 탭 콜백
  final VoidCallback? onActionTap;

  /// 배경색
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: TossSpacing.md,
        vertical: TossSpacing.sm,
      ),
      color: backgroundColor ?? colors.blue50,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: colors.primary),
              const SizedBox(width: TossSpacing.xs),
            ],
            Expanded(
              child: Text(
                text,
                style: TossTextStyle.caption(color: colors.blue700),
              ),
            ),
            if (action != null)
              GestureDetector(
                onTap: onActionTap,
                child: Text(
                  action!,
                  style: TossTextStyle.caption(
                    color: colors.primary,
                    weight: TossFontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
