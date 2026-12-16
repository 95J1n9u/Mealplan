import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 자산 유형
enum TossAssetType {
  /// 은행
  bank,

  /// 증권
  stock,

  /// 카드
  card,

  /// 보험
  insurance,

  /// 연금
  pension,

  /// 부동산
  realEstate,

  /// 암호화폐
  crypto,

  /// 기타
  other,
}

/// 자산 변동 방향
enum TossAssetChangeDirection {
  /// 상승
  up,

  /// 하락
  down,

  /// 변동 없음
  unchanged,
}

/// 토스 스타일 자산 표시
///
/// 금융 자산을 표시하는 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossAssetCard(
///   name: '토스뱅크 통장',
///   balance: 1234567,
///   type: TossAssetType.bank,
///   iconUrl: 'https://example.com/icon.png',
/// )
///
/// TossAssetSummary(
///   totalBalance: 50000000,
///   assets: [
///     TossAssetData(name: '예금', amount: 30000000, type: TossAssetType.bank),
///     TossAssetData(name: '주식', amount: 20000000, type: TossAssetType.stock),
///   ],
/// )
/// ```
class TossAssetCard extends StatelessWidget {
  const TossAssetCard({
    super.key,
    required this.name,
    required this.balance,
    this.type = TossAssetType.bank,
    this.iconUrl,
    this.icon,
    this.subtitle,
    this.change,
    this.changePercent,
    this.changeDirection,
    this.onTap,
    this.showChevron = true,
  });

  /// 자산명
  final String name;

  /// 잔액
  final int balance;

  /// 자산 유형
  final TossAssetType type;

  /// 아이콘 URL
  final String? iconUrl;

  /// 아이콘 위젯
  final Widget? icon;

  /// 부제목
  final String? subtitle;

  /// 변동 금액
  final int? change;

  /// 변동 퍼센트
  final double? changePercent;

  /// 변동 방향
  final TossAssetChangeDirection? changeDirection;

  /// 탭 콜백
  final VoidCallback? onTap;

  /// 화살표 표시
  final bool showChevron;

  String _formatAmount(int amount) {
    final absAmount = amount.abs();
    if (absAmount >= 100000000) {
      final billions = absAmount / 100000000;
      return '${billions.toStringAsFixed(billions.truncate() == billions ? 0 : 1)}억';
    } else if (absAmount >= 10000) {
      final tenThousands = absAmount / 10000;
      return '${tenThousands.toStringAsFixed(tenThousands.truncate() == tenThousands ? 0 : 1)}만';
    }
    return _formatNumber(absAmount);
  }

  String _formatNumber(int number) {
    return number.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
  }

  Color _getTypeColor(BuildContext context) {
    final colors = context.tossColors;
    switch (type) {
      case TossAssetType.bank:
        return colors.primary;
      case TossAssetType.stock:
        return colors.green500;
      case TossAssetType.card:
        return colors.orange500;
      case TossAssetType.insurance:
        return const Color(0xFF9B59B6);
      case TossAssetType.pension:
        return const Color(0xFFE91E63);
      case TossAssetType.realEstate:
        return const Color(0xFF795548);
      case TossAssetType.crypto:
        return const Color(0xFFF7931A);
      case TossAssetType.other:
        return colors.grey500;
    }
  }

  IconData _getTypeIcon() {
    switch (type) {
      case TossAssetType.bank:
        return Icons.account_balance;
      case TossAssetType.stock:
        return Icons.show_chart;
      case TossAssetType.card:
        return Icons.credit_card;
      case TossAssetType.insurance:
        return Icons.security;
      case TossAssetType.pension:
        return Icons.elderly;
      case TossAssetType.realEstate:
        return Icons.home;
      case TossAssetType.crypto:
        return Icons.currency_bitcoin;
      case TossAssetType.other:
        return Icons.attach_money;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final typeColor = _getTypeColor(context);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(TossSpacing.md),
        decoration: BoxDecoration(
          color: colors.grey50,
          borderRadius: TossRadius.borderMd,
        ),
        child: Row(
          children: [
            // 아이콘
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: typeColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: icon ??
                  (iconUrl != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            iconUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return Icon(
                                _getTypeIcon(),
                                color: typeColor,
                                size: 24,
                              );
                            },
                          ),
                        )
                      : Icon(
                          _getTypeIcon(),
                          color: typeColor,
                          size: 24,
                        )),
            ),
            const SizedBox(width: TossSpacing.md),

            // 정보
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TossTextStyle.body(
                      color: colors.grey900,
                      weight: TossFontWeight.medium,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: TossTextStyle.caption(color: colors.grey500),
                    ),
                ],
              ),
            ),

            // 금액
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${_formatNumber(balance)}원',
                  style: TossTextStyle.body(
                    color: colors.grey900,
                    weight: TossFontWeight.bold,
                  ),
                ),
                if (change != null || changePercent != null)
                  _buildChangeText(context),
              ],
            ),

            if (showChevron && onTap != null) ...[
              const SizedBox(width: TossSpacing.sm),
              Icon(
                Icons.chevron_right,
                color: colors.grey400,
                size: 20,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChangeText(BuildContext context) {
    final colors = context.tossColors;
    final direction = changeDirection ?? TossAssetChangeDirection.unchanged;

    Color textColor;
    String prefix;

    switch (direction) {
      case TossAssetChangeDirection.up:
        textColor = colors.red500;
        prefix = '+';
        break;
      case TossAssetChangeDirection.down:
        textColor = colors.primary;
        prefix = '-';
        break;
      case TossAssetChangeDirection.unchanged:
        textColor = colors.grey500;
        prefix = '';
        break;
    }

    String text = '';
    if (change != null) {
      text = '$prefix${_formatAmount(change!)}원';
    }
    if (changePercent != null) {
      final percentText = '${changePercent!.toStringAsFixed(2)}%';
      text = text.isEmpty ? '$prefix$percentText' : '$text ($prefix$percentText)';
    }

    return Text(
      text,
      style: TossTextStyle.caption(color: textColor),
    );
  }
}

/// 자산 데이터
class TossAssetData {
  const TossAssetData({
    required this.name,
    required this.amount,
    this.type = TossAssetType.other,
    this.color,
  });

  /// 자산명
  final String name;

  /// 금액
  final int amount;

  /// 유형
  final TossAssetType type;

  /// 색상
  final Color? color;
}

/// 자산 요약
class TossAssetSummary extends StatelessWidget {
  const TossAssetSummary({
    super.key,
    required this.totalBalance,
    required this.assets,
    this.title = '총 자산',
    this.showChart = true,
    this.onTap,
  });

  /// 총 자산
  final int totalBalance;

  /// 자산 목록
  final List<TossAssetData> assets;

  /// 제목
  final String title;

  /// 차트 표시
  final bool showChart;

  /// 탭 콜백
  final VoidCallback? onTap;

  String _formatNumber(int number) {
    return number.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(TossSpacing.lg),
        decoration: BoxDecoration(
          color: colors.grey50,
          borderRadius: TossRadius.borderLg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 헤더
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: TossTextStyle.body(color: colors.grey500),
                ),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right,
                    color: colors.grey400,
                    size: 20,
                  ),
              ],
            ),
            const SizedBox(height: TossSpacing.xs),

            // 총 금액
            Text(
              '${_formatNumber(totalBalance)}원',
              style: TossTextStyle.t1(
                color: colors.grey900,
                weight: TossFontWeight.bold,
              ),
            ),

            // 차트
            if (showChart && assets.isNotEmpty) ...[
              const SizedBox(height: TossSpacing.md),
              _TossAssetChart(
                assets: assets,
                total: totalBalance,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 자산 차트
class _TossAssetChart extends StatelessWidget {
  const _TossAssetChart({
    required this.assets,
    required this.total,
  });

  final List<TossAssetData> assets;
  final int total;

  Color _getTypeColor(BuildContext context, TossAssetType type) {
    final colors = context.tossColors;
    switch (type) {
      case TossAssetType.bank:
        return colors.primary;
      case TossAssetType.stock:
        return colors.green500;
      case TossAssetType.card:
        return colors.orange500;
      case TossAssetType.insurance:
        return const Color(0xFF9B59B6);
      case TossAssetType.pension:
        return const Color(0xFFE91E63);
      case TossAssetType.realEstate:
        return const Color(0xFF795548);
      case TossAssetType.crypto:
        return const Color(0xFFF7931A);
      case TossAssetType.other:
        return colors.grey500;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      children: [
        // 바 차트
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 8,
            child: Row(
              children: assets.map((asset) {
                final ratio = total > 0 ? asset.amount / total : 0.0;
                return Expanded(
                  flex: (ratio * 100).round().clamp(1, 100),
                  child: Container(
                    color: asset.color ?? _getTypeColor(context, asset.type),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: TossSpacing.md),

        // 범례
        Wrap(
          spacing: TossSpacing.md,
          runSpacing: TossSpacing.xs,
          children: assets.map((asset) {
            final color = asset.color ?? _getTypeColor(context, asset.type);
            final ratio = total > 0 ? (asset.amount / total * 100) : 0.0;

            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '${asset.name} ${ratio.toStringAsFixed(0)}%',
                  style: TossTextStyle.caption(color: colors.grey600),
                ),
              ],
            );
          }).toList(),
        ),
      ],
    );
  }
}

/// 자산 목록
class TossAssetList extends StatelessWidget {
  const TossAssetList({
    super.key,
    required this.assets,
    this.title,
    this.onAssetTap,
    this.showDividers = true,
  });

  /// 자산 목록
  final List<TossAssetCard> assets;

  /// 제목
  final String? title;

  /// 자산 탭 콜백
  final void Function(int index)? onAssetTap;

  /// 구분선 표시
  final bool showDividers;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Text(
            title!,
            style: TossTextStyle.t3(
              color: colors.grey900,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: TossSpacing.md),
        ],
        ...List.generate(assets.length, (index) {
          return Column(
            children: [
              assets[index],
              if (showDividers && index < assets.length - 1)
                const SizedBox(height: TossSpacing.sm),
            ],
          );
        }),
      ],
    );
  }
}

/// 자산 변동 카드
class TossAssetChangeCard extends StatelessWidget {
  const TossAssetChangeCard({
    super.key,
    required this.title,
    required this.currentValue,
    required this.previousValue,
    this.period = '어제 대비',
    this.onTap,
  });

  /// 제목
  final String title;

  /// 현재 값
  final int currentValue;

  /// 이전 값
  final int previousValue;

  /// 기간
  final String period;

  /// 탭 콜백
  final VoidCallback? onTap;

  String _formatNumber(int number) {
    return number.abs().toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final change = currentValue - previousValue;
    final changePercent = previousValue != 0
        ? ((change / previousValue) * 100)
        : 0.0;

    final isPositive = change > 0;
    final isNegative = change < 0;
    final changeColor = isPositive
        ? colors.red500
        : isNegative
            ? colors.primary
            : colors.grey500;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(TossSpacing.lg),
        decoration: BoxDecoration(
          color: colors.grey50,
          borderRadius: TossRadius.borderLg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: TossTextStyle.body(color: colors.grey500),
                ),
                Text(
                  period,
                  style: TossTextStyle.caption(color: colors.grey400),
                ),
              ],
            ),
            const SizedBox(height: TossSpacing.sm),
            Text(
              '${_formatNumber(currentValue)}원',
              style: TossTextStyle.t2(
                color: colors.grey900,
                weight: TossFontWeight.bold,
              ),
            ),
            const SizedBox(height: TossSpacing.xs),
            Row(
              children: [
                Icon(
                  isPositive
                      ? Icons.arrow_drop_up
                      : isNegative
                          ? Icons.arrow_drop_down
                          : Icons.remove,
                  color: changeColor,
                  size: 20,
                ),
                Text(
                  '${isPositive ? '+' : ''}${_formatNumber(change)}원',
                  style: TossTextStyle.body(
                    color: changeColor,
                    weight: TossFontWeight.medium,
                  ),
                ),
                const SizedBox(width: TossSpacing.xs),
                Text(
                  '(${isPositive ? '+' : ''}${changePercent.toStringAsFixed(2)}%)',
                  style: TossTextStyle.caption(color: changeColor),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 자산 비율 표시
class TossAssetRatio extends StatelessWidget {
  const TossAssetRatio({
    super.key,
    required this.items,
    this.height = 40,
    this.spacing = 2,
    this.borderRadius = 8,
    this.showLabels = true,
    this.animated = true,
  });

  /// 항목 목록
  final List<TossAssetRatioItem> items;

  /// 높이
  final double height;

  /// 간격
  final double spacing;

  /// 모서리 둥글기
  final double borderRadius;

  /// 라벨 표시
  final bool showLabels;

  /// 애니메이션
  final bool animated;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final total = items.fold<double>(0, (sum, item) => sum + item.value);

    return Column(
      children: [
        // 바
        ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: SizedBox(
            height: height,
            child: Row(
              children: List.generate(items.length * 2 - 1, (index) {
                if (index.isOdd) {
                  return SizedBox(width: spacing);
                }
                final item = items[index ~/ 2];
                final ratio = total > 0 ? item.value / total : 0.0;

                return Expanded(
                  flex: (ratio * 100).round().clamp(1, 100),
                  child: animated
                      ? TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: TossDuration.slow,
                          curve: TossCurves.expo,
                          builder: (context, value, child) {
                            return Container(
                              decoration: BoxDecoration(
                                color: item.color.withValues(alpha: value),
                              ),
                            );
                          },
                        )
                      : Container(color: item.color),
                );
              }),
            ),
          ),
        ),

        // 라벨
        if (showLabels) ...[
          const SizedBox(height: TossSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: items.map((item) {
              final ratio = total > 0 ? (item.value / total * 100) : 0.0;

              return Column(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: item.color,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        item.label,
                        style: TossTextStyle.caption(color: colors.grey600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${ratio.toStringAsFixed(1)}%',
                    style: TossTextStyle.caption(
                      color: colors.grey900,
                      weight: TossFontWeight.bold,
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

/// 자산 비율 항목
class TossAssetRatioItem {
  const TossAssetRatioItem({
    required this.label,
    required this.value,
    required this.color,
  });

  /// 라벨
  final String label;

  /// 값
  final double value;

  /// 색상
  final Color color;
}
