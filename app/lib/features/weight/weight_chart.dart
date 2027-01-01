import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'weight_log.dart';

/// 세로축 눈금: 기록이 다 들어가고 숫자가 깔끔하게 (0.5·1·2·5·10kg 간격, 2~4칸).
/// 조금 바뀐 걸 크게 보이게 하지 않으려고 적어도 2kg 폭은 보여 줘요.
List<double> weightTicks(Iterable<double> kgs) {
  var lo = kgs.reduce(math.min);
  var hi = kgs.reduce(math.max);
  if (hi - lo < 2) {
    final mid = (hi + lo) / 2;
    lo = mid - 1;
    hi = mid + 1;
  }
  for (final step in const [0.5, 1.0, 2.0, 5.0, 10.0, 20.0, 50.0]) {
    final from = (lo / step).floor();
    final to = (hi / step).ceil();
    if (to - from <= 4) return [for (var i = from; i <= to; i++) i * step];
  }
  return [lo, hi];
}

/// 몸무게 변화 꺾은선. 누르거나 밀면 그날 숫자가 보여요.
class WeightChart extends StatefulWidget {
  const WeightChart({super.key, required this.entries});

  /// 날짜가 이른 것부터, 2개 이상
  final List<WeightEntry> entries;

  @override
  State<WeightChart> createState() => _WeightChartState();
}

class _WeightChartState extends State<WeightChart> {
  static const _left = 40.0, _right = 12.0, _top = 34.0, _bottom = 24.0;
  int? _at;

  @override
  void didUpdateWidget(WeightChart old) {
    super.didUpdateWidget(old);
    if (old.entries != widget.entries) _at = null;
  }

  /// 기록 사이 날짜 수만큼 벌려서 그려요 (빠뜨린 날이 있어도 기울기가 맞게)
  List<double> _xs(double width) {
    final e = widget.entries;
    final first = e.first.date;
    final span = math.max(1, e.last.date.difference(first).inHours / 24);
    final plot = width - _left - _right;
    return [
      for (final w in e)
        _left + plot * (w.date.difference(first).inHours / 24) / span,
    ];
  }

  void _touch(double dx, double width) {
    final xs = _xs(width);
    var best = 0;
    for (var i = 1; i < xs.length; i++) {
      if ((xs[i] - dx).abs() < (xs[best] - dx).abs()) best = i;
    }
    if (best != _at) setState(() => _at = best);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entries;
    final label =
        '몸무게 변화: ${mdKo(e.first.date)} ${fmtKg(e.first.kg)}kg에서 '
        '${mdKo(e.last.date)} ${fmtKg(e.last.kg)}kg';
    return Semantics(
      label: label,
      child: LayoutBuilder(
        builder: (context, c) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _touch(d.localPosition.dx, c.maxWidth),
          onHorizontalDragUpdate: (d) => _touch(d.localPosition.dx, c.maxWidth),
          child: CustomPaint(
            size: Size(c.maxWidth, 200),
            painter: _ChartPainter(
              entries: e,
              xs: _xs(c.maxWidth),
              ticks: weightTicks(e.map((w) => w.kg)),
              at: _at,
              scaler: MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: 1.2),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.entries,
    required this.xs,
    required this.ticks,
    required this.at,
    required this.scaler,
  });

  final List<WeightEntry> entries;
  final List<double> xs;
  final List<double> ticks;
  final int? at;
  final TextScaler scaler;

  TextPainter _text(String s, Color color, {bool bold = false}) => TextPainter(
    text: TextSpan(
      text: s,
      style: TossTextStyle.st13(
        color: color,
        weight: bold ? TossFontWeight.semiBold : TossFontWeight.regular,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    const top = _WeightChartState._top;
    final bottom = size.height - _WeightChartState._bottom;
    final right = size.width - _WeightChartState._right;
    double y(double kg) =>
        bottom -
        (bottom - top) * (kg - ticks.first) / (ticks.last - ticks.first);

    final grid = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    for (final t in ticks) {
      canvas.drawLine(
        Offset(_WeightChartState._left, y(t)),
        Offset(right, y(t)),
        grid,
      );
      final l = _text(fmtKg(t), AppColors.hint);
      l.paint(canvas, Offset(0, y(t) - l.height / 2));
    }
    final from = _text(mdKo(entries.first.date), AppColors.hint);
    from.paint(canvas, Offset(_WeightChartState._left, bottom + 8));
    final to = _text(mdKo(entries.last.date), AppColors.hint);
    to.paint(canvas, Offset(right - to.width, bottom + 8));

    final points = [
      for (var i = 0; i < entries.length; i++) Offset(xs[i], y(entries[i].kg)),
    ];
    final line = Path()..addPolygon(points, false);
    final area = Path.from(line)
      ..lineTo(points.last.dx, bottom)
      ..lineTo(points.first.dx, bottom)
      ..close();
    canvas.drawPath(
      area,
      Paint()..color = AppColors.primary.withValues(alpha: 0.08),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // 고른 날(없으면 마지막 날)에만 점을 찍어요
    final i = at ?? entries.length - 1;
    final p = points[i];
    if (at != null) {
      canvas.drawLine(
        Offset(p.dx, top),
        Offset(p.dx, bottom),
        Paint()
          ..color = TossColors.grey400
          ..strokeWidth = 1,
      );
    }
    canvas.drawCircle(p, 7, Paint()..color = AppColors.surface);
    canvas.drawCircle(p, 5, Paint()..color = AppColors.primary);
    // 마지막 몸무게는 그래프 위에 크게 적혀 있어서, 고른 날 숫자만 맨 위에 적어요
    if (at == null) return;
    final tip = _text(
      '${mdKo(entries[i].date)}  ${fmtKg(entries[i].kg)}kg',
      AppColors.title,
      bold: true,
    );
    final x = (p.dx - tip.width / 2).clamp(
      _WeightChartState._left,
      right - tip.width,
    );
    tip.paint(canvas, Offset(x, 4));
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.entries != entries || old.at != at || old.scaler != scaler;
}
