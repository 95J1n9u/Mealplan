import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../models/models.dart';
import 'theme.dart';

String fmt(double v) => v.round().toString();

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

String weekdayKo(DateTime d) => _weekdays[d.weekday - 1];

String mdKo(DateTime d) => '${d.month}/${d.day}';

/// "열량 1,820 · 단 112 · 탄 205 · 지 54" 한 줄
class MacroLine extends StatelessWidget {
  const MacroLine(this.n, {super.key, this.style});

  final Nutrition n;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final s = style ?? Theme.of(context).textTheme.bodySmall;
    return Wrap(
      spacing: 10,
      children: [
        Text(
          '${fmt(n.kcal)}kcal',
          style: s?.copyWith(fontWeight: FontWeight.w600),
        ),
        _dot('단', n.proteinG, MacroColors.protein, s),
        _dot('탄', n.carbG, MacroColors.carb, s),
        _dot('지', n.fatG, MacroColors.fat, s),
      ],
    );
  }

  Widget _dot(String label, double v, Color c, TextStyle? s) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      ),
      const SizedBox(width: 3),
      Text('$label ${fmt(v)}g', style: s),
    ],
  );
}

/// 목표 대비 하루 합계 막대 4개
class TargetBars extends StatelessWidget {
  const TargetBars({super.key, required this.totals, required this.targets});

  final Nutrition totals;
  final Nutrition targets;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _bar(
          context,
          '열량',
          totals.kcal,
          targets.kcal,
          'kcal',
          MacroColors.kcal,
        ),
        _bar(
          context,
          '단백질',
          totals.proteinG,
          targets.proteinG,
          'g',
          MacroColors.protein,
        ),
        _bar(
          context,
          '탄수화물',
          totals.carbG,
          targets.carbG,
          'g',
          MacroColors.carb,
        ),
        _bar(context, '지방', totals.fatG, targets.fatG, 'g', MacroColors.fat),
      ],
    );
  }

  Widget _bar(
    BuildContext context,
    String label,
    double v,
    double target,
    String unit,
    Color color,
  ) {
    final ratio = target <= 0 ? 0.0 : (v / target).clamp(0.0, 1.25);
    final text = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(width: 56, child: Text(label, style: text)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio / 1.25,
                minHeight: 8,
                color: color,
                backgroundColor: color.withValues(alpha: 0.12),
              ),
            ),
          ),
          SizedBox(
            width: 104,
            child: Text(
              '${fmt(v)} / ${fmt(target)}$unit',
              textAlign: TextAlign.right,
              style: text,
            ),
          ),
        ],
      ),
    );
  }
}

/// 불러오기 실패 화면: 메시지와 다시 시도
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final e = toApiException(error);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              e.isOffline ? Icons.wifi_off : Icons.error_outline,
              size: 40,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(e.message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              TextButton(onPressed: onRetry, child: const Text('다시 시도')),
            ],
          ],
        ),
      ),
    );
  }
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

void showError(BuildContext context, Object error) =>
    showSnack(context, toApiException(error).message);

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.tertiaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: const Text(
        '오프라인이에요. 마지막으로 받은 내용을 보여줘요 (읽기만 가능).',
        style: TextStyle(fontSize: 13),
      ),
    );
  }
}

/// 유료 기능·횟수 제한에 걸렸을 때: 안내하고 구독 화면으로 보내요.
Future<void> askUpgrade(
  BuildContext context,
  String message, {
  String action = '구독 알아보기',
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => ctx.pop(), child: const Text('닫기')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(120, 40)),
          onPressed: () {
            ctx.pop();
            context.push('/paywall');
          },
          child: Text(action),
        ),
      ],
    ),
  );
}
