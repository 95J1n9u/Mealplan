import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';

/// 차트 데이터 포인트
class TossChartData {
  const TossChartData({
    required this.label,
    required this.value,
    this.color,
  });

  /// 라벨
  final String label;

  /// 값
  final double value;

  /// 색상
  final Color? color;
}

/// 토스 스타일 바 차트
///
/// 막대 차트 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossBarChart(
///   data: [
///     TossChartData(label: '1월', value: 100),
///     TossChartData(label: '2월', value: 150),
///     TossChartData(label: '3월', value: 80),
///   ],
/// )
/// ```
class TossBarChart extends StatefulWidget {
  const TossBarChart({
    super.key,
    required this.data,
    this.height = 200,
    this.barWidth = 24,
    this.barSpacing = 16,
    this.barColor,
    this.showLabels = true,
    this.showValues = true,
    this.animated = true,
    this.horizontal = false,
  });

  /// 차트 데이터
  final List<TossChartData> data;

  /// 높이
  final double height;

  /// 바 너비
  final double barWidth;

  /// 바 간격
  final double barSpacing;

  /// 바 색상
  final Color? barColor;

  /// 라벨 표시
  final bool showLabels;

  /// 값 표시
  final bool showValues;

  /// 애니메이션
  final bool animated;

  /// 가로 방향
  final bool horizontal;

  @override
  State<TossBarChart> createState() => _TossBarChartState();
}

class _TossBarChartState extends State<TossBarChart>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: TossDuration.slow,
      vsync: this,
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: TossCurves.expo,
    );

    if (widget.animated) {
      _controller.forward();
    } else {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final maxValue = widget.data.map((d) => d.value).reduce(math.max);

    if (widget.horizontal) {
      return _buildHorizontalChart(context, maxValue);
    }

    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: widget.data.map((item) {
              final ratio = maxValue > 0 ? item.value / maxValue : 0.0;
              final barHeight = (widget.height - 40) * ratio * _animation.value;
              final color = item.color ?? widget.barColor ?? colors.primary;

              return Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (widget.showValues)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        _formatValue(item.value),
                        style: TossTextStyle.caption(
                          color: colors.grey600,
                          weight: TossFontWeight.medium,
                        ),
                      ),
                    ),
                  Container(
                    width: widget.barWidth,
                    height: barHeight.clamp(0, widget.height - 40),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  if (widget.showLabels)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        item.label,
                        style: TossTextStyle.caption(color: colors.grey500),
                      ),
                    ),
                ],
              );
            }).toList(),
          );
        },
      ),
    );
  }

  Widget _buildHorizontalChart(BuildContext context, double maxValue) {
    final colors = context.tossColors;

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: widget.data.map((item) {
            final ratio = maxValue > 0 ? item.value / maxValue : 0.0;
            final color = item.color ?? widget.barColor ?? colors.primary;

            return Padding(
              padding: EdgeInsets.only(bottom: widget.barSpacing),
              child: Row(
                children: [
                  if (widget.showLabels)
                    SizedBox(
                      width: 60,
                      child: Text(
                        item.label,
                        style: TossTextStyle.caption(color: colors.grey600),
                      ),
                    ),
                  Expanded(
                    child: Container(
                      height: widget.barWidth,
                      decoration: BoxDecoration(
                        color: colors.grey100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: ratio * _animation.value,
                        child: Container(
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.showValues)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: SizedBox(
                        width: 50,
                        child: Text(
                          _formatValue(item.value),
                          style: TossTextStyle.caption(
                            color: colors.grey900,
                            weight: TossFontWeight.medium,
                          ),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  String _formatValue(double value) {
    if (value >= 10000) {
      return '${(value / 10000).toStringAsFixed(1)}만';
    }
    return value.toStringAsFixed(0);
  }
}

/// 토스 스타일 라인 차트
class TossLineChart extends StatefulWidget {
  const TossLineChart({
    super.key,
    required this.data,
    this.height = 200,
    this.lineColor,
    this.lineWidth = 2,
    this.showDots = true,
    this.showArea = true,
    this.showLabels = true,
    this.animated = true,
  });

  /// 차트 데이터
  final List<TossChartData> data;

  /// 높이
  final double height;

  /// 선 색상
  final Color? lineColor;

  /// 선 두께
  final double lineWidth;

  /// 점 표시
  final bool showDots;

  /// 영역 표시
  final bool showArea;

  /// 라벨 표시
  final bool showLabels;

  /// 애니메이션
  final bool animated;

  @override
  State<TossLineChart> createState() => _TossLineChartState();
}

class _TossLineChartState extends State<TossLineChart>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: TossDuration.slow,
      vsync: this,
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: TossCurves.expo,
    );

    if (widget.animated) {
      _controller.forward();
    } else {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final lineColor = widget.lineColor ?? colors.primary;

    return Column(
      children: [
        SizedBox(
          height: widget.height - (widget.showLabels ? 30 : 0),
          child: AnimatedBuilder(
            animation: _animation,
            builder: (context, child) {
              return CustomPaint(
                size: Size.infinite,
                painter: _LineChartPainter(
                  data: widget.data,
                  lineColor: lineColor,
                  lineWidth: widget.lineWidth,
                  showDots: widget.showDots,
                  showArea: widget.showArea,
                  progress: _animation.value,
                ),
              );
            },
          ),
        ),
        if (widget.showLabels)
          SizedBox(
            height: 30,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: widget.data.map((item) {
                return Text(
                  item.label,
                  style: TossTextStyle.caption(color: colors.grey500),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter({
    required this.data,
    required this.lineColor,
    required this.lineWidth,
    required this.showDots,
    required this.showArea,
    required this.progress,
  });

  final List<TossChartData> data;
  final Color lineColor;
  final double lineWidth;
  final bool showDots;
  final bool showArea;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final maxValue = data.map((d) => d.value).reduce(math.max);
    final minValue = data.map((d) => d.value).reduce(math.min);
    final range = maxValue - minValue;

    final points = <Offset>[];
    for (var i = 0; i < data.length; i++) {
      final x = (i / (data.length - 1)) * size.width;
      final normalizedValue = range > 0
          ? (data[i].value - minValue) / range
          : 0.5;
      final y = size.height - (normalizedValue * size.height * 0.8 + size.height * 0.1);
      points.add(Offset(x, y));
    }

    // 그라데이션 영역
    if (showArea && points.length > 1) {
      final areaPath = Path()
        ..moveTo(0, size.height)
        ..lineTo(points.first.dx, points.first.dy);

      for (var i = 1; i < (points.length * progress).ceil(); i++) {
        areaPath.lineTo(points[i].dx, points[i].dy);
      }

      final lastIndex = ((points.length - 1) * progress).floor();
      areaPath.lineTo(points[lastIndex].dx, size.height);
      areaPath.close();

      final gradient = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.3),
          lineColor.withValues(alpha: 0.0),
        ],
      );

      final areaPaint = Paint()
        ..shader = gradient.createShader(Rect.fromLTWH(0, 0, size.width, size.height));

      canvas.drawPath(areaPath, areaPaint);
    }

    // 선
    if (points.length > 1) {
      final linePath = Path()..moveTo(points.first.dx, points.first.dy);

      for (var i = 1; i < (points.length * progress).ceil(); i++) {
        linePath.lineTo(points[i].dx, points[i].dy);
      }

      final linePaint = Paint()
        ..color = lineColor
        ..strokeWidth = lineWidth
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      canvas.drawPath(linePath, linePaint);
    }

    // 점
    if (showDots) {
      final dotPaint = Paint()..color = lineColor;
      final dotBorderPaint = Paint()
        ..color = Colors.white
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;

      for (var i = 0; i < (points.length * progress).ceil(); i++) {
        canvas.drawCircle(points[i], 5, dotPaint);
        canvas.drawCircle(points[i], 5, dotBorderPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

/// 토스 스타일 파이 차트
class TossPieChart extends StatefulWidget {
  const TossPieChart({
    super.key,
    required this.data,
    this.size = 200,
    this.strokeWidth = 30,
    this.showLabels = true,
    this.showPercentage = true,
    this.animated = true,
    this.centerWidget,
  });

  /// 차트 데이터
  final List<TossChartData> data;

  /// 크기
  final double size;

  /// 두께
  final double strokeWidth;

  /// 라벨 표시
  final bool showLabels;

  /// 퍼센트 표시
  final bool showPercentage;

  /// 애니메이션
  final bool animated;

  /// 중앙 위젯
  final Widget? centerWidget;

  @override
  State<TossPieChart> createState() => _TossPieChartState();
}

class _TossPieChartState extends State<TossPieChart>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: TossDuration.slow,
      vsync: this,
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: TossCurves.expo,
    );

    if (widget.animated) {
      _controller.forward();
    } else {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<Color> _getDefaultColors(BuildContext context) {
    final colors = context.tossColors;
    return [
      colors.primary,
      colors.green500,
      colors.orange500,
      colors.red500,
      const Color(0xFF9B59B6),
      const Color(0xFF1ABC9C),
      const Color(0xFFE91E63),
      const Color(0xFF795548),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final defaultColors = _getDefaultColors(context);
    final total = widget.data.fold<double>(0, (sum, item) => sum + item.value);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _animation,
                builder: (context, child) {
                  return CustomPaint(
                    size: Size(widget.size, widget.size),
                    painter: _PieChartPainter(
                      data: widget.data,
                      colors: defaultColors,
                      strokeWidth: widget.strokeWidth,
                      progress: _animation.value,
                    ),
                  );
                },
              ),
              if (widget.centerWidget != null) widget.centerWidget!,
            ],
          ),
        ),
        if (widget.showLabels) ...[
          const SizedBox(height: TossSpacing.md),
          Wrap(
            spacing: TossSpacing.md,
            runSpacing: TossSpacing.xs,
            alignment: WrapAlignment.center,
            children: List.generate(widget.data.length, (index) {
              final item = widget.data[index];
              final color = item.color ?? defaultColors[index % defaultColors.length];
              final percentage = total > 0 ? (item.value / total * 100) : 0.0;

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    widget.showPercentage
                        ? '${item.label} ${percentage.toStringAsFixed(0)}%'
                        : item.label,
                    style: TossTextStyle.caption(color: colors.grey600),
                  ),
                ],
              );
            }),
          ),
        ],
      ],
    );
  }
}

class _PieChartPainter extends CustomPainter {
  _PieChartPainter({
    required this.data,
    required this.colors,
    required this.strokeWidth,
    required this.progress,
  });

  final List<TossChartData> data;
  final List<Color> colors;
  final double strokeWidth;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final total = data.fold<double>(0, (sum, item) => sum + item.value);
    if (total == 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    var startAngle = -math.pi / 2;

    for (var i = 0; i < data.length; i++) {
      final sweepAngle = (data[i].value / total) * 2 * math.pi * progress;
      final color = data[i].color ?? colors[i % colors.length];

      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        paint,
      );

      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _PieChartPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

/// 토스 스타일 진행률 차트
class TossProgressChart extends StatelessWidget {
  const TossProgressChart({
    super.key,
    required this.value,
    required this.maxValue,
    this.size = 120,
    this.strokeWidth = 12,
    this.color,
    this.backgroundColor,
    this.centerWidget,
    this.showPercentage = true,
  });

  /// 현재 값
  final double value;

  /// 최대 값
  final double maxValue;

  /// 크기
  final double size;

  /// 두께
  final double strokeWidth;

  /// 색상
  final Color? color;

  /// 배경 색상
  final Color? backgroundColor;

  /// 중앙 위젯
  final Widget? centerWidget;

  /// 퍼센트 표시
  final bool showPercentage;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final progressColor = color ?? colors.primary;
    final bgColor = backgroundColor ?? colors.grey100;
    final percentage = maxValue > 0 ? (value / maxValue * 100) : 0.0;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: percentage / 100),
            duration: TossDuration.slow,
            curve: TossCurves.expo,
            builder: (context, animatedValue, child) {
              return CustomPaint(
                size: Size(size, size),
                painter: _ProgressChartPainter(
                  progress: animatedValue,
                  color: progressColor,
                  backgroundColor: bgColor,
                  strokeWidth: strokeWidth,
                ),
              );
            },
          ),
          centerWidget ??
              (showPercentage
                  ? Text(
                      '${percentage.toStringAsFixed(0)}%',
                      style: TossTextStyle.t2(
                        color: colors.grey900,
                        weight: TossFontWeight.bold,
                      ),
                    )
                  : const SizedBox.shrink()),
        ],
      ),
    );
  }
}

class _ProgressChartPainter extends CustomPainter {
  _ProgressChartPainter({
    required this.progress,
    required this.color,
    required this.backgroundColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color backgroundColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // 배경
    final bgPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);

    // 진행률
    final progressPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ProgressChartPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

/// 간단한 스파크라인 차트
class TossSparkline extends StatelessWidget {
  const TossSparkline({
    super.key,
    required this.data,
    this.width = 100,
    this.height = 30,
    this.lineColor,
    this.lineWidth = 1.5,
    this.showDot = true,
  });

  /// 데이터
  final List<double> data;

  /// 너비
  final double width;

  /// 높이
  final double height;

  /// 선 색상
  final Color? lineColor;

  /// 선 두께
  final double lineWidth;

  /// 마지막 점 표시
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final color = lineColor ?? colors.primary;

    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _SparklinePainter(
          data: data,
          color: color,
          lineWidth: lineWidth,
          showDot: showDot,
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({
    required this.data,
    required this.color,
    required this.lineWidth,
    required this.showDot,
  });

  final List<double> data;
  final Color color;
  final double lineWidth;
  final bool showDot;

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final maxValue = data.reduce(math.max);
    final minValue = data.reduce(math.min);
    final range = maxValue - minValue;

    final points = <Offset>[];
    for (var i = 0; i < data.length; i++) {
      final x = (i / (data.length - 1)) * size.width;
      final normalizedValue = range > 0
          ? (data[i] - minValue) / range
          : 0.5;
      final y = size.height - (normalizedValue * size.height * 0.8 + size.height * 0.1);
      points.add(Offset(x, y));
    }

    if (points.length > 1) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        path.lineTo(points[i].dx, points[i].dy);
      }

      final paint = Paint()
        ..color = color
        ..strokeWidth = lineWidth
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      canvas.drawPath(path, paint);
    }

    if (showDot && points.isNotEmpty) {
      final dotPaint = Paint()..color = color;
      canvas.drawCircle(points.last, 3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.data != data;
  }
}
