import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/ui/theme.dart';

/// [count]칸 돌림판에서 [index]번 칸이 맨 위 바늘에 오는 각도 (0~1바퀴).
/// 0번 칸은 맨 위에서 시작해 시계 방향으로 이어져요.
double stopTurn(int index, int count) => 1 - (index + 0.5) / count;

/// 돌림판 그림. [turns]바퀴 돌아간 모습이에요.
class RouletteWheel extends StatelessWidget {
  const RouletteWheel({super.key, required this.names, required this.turns});

  final List<String> names;
  final double turns;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Transform.rotate(
              angle: turns * 2 * math.pi,
              child: CustomPaint(
                size: Size.infinite,
                painter: _WheelPainter(names),
              ),
            ),
          ),
          // 맨 위 바늘
          CustomPaint(size: const Size(22, 24), painter: _PinPainter()),
        ],
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.names);

  final List<String> names;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final each = 2 * math.pi / names.length;
    final rect = Rect.fromCircle(center: c, radius: r);
    final fills = [
      AppColors.primary,
      TossColors.blue100,
      TossColors.blue300,
      TossColors.blue50,
    ];
    for (var i = 0; i < names.length; i++) {
      // 칸 수가 홀수여도 이웃 칸과 첫 칸·끝 칸의 색이 겹치지 않게 해요
      final k = i == names.length - 1 && i % 4 == 0 && i > 0 ? 2 : i % 4;
      final from = -math.pi / 2 + each * i;
      canvas.drawArc(rect, from, each, true, Paint()..color = fills[k]);
      _name(canvas, c, r, from + each / 2, names[i], dark: k == 0);
    }
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = AppColors.primary,
    );
    canvas.drawCircle(c, r * 0.13, Paint()..color = AppColors.surface);
  }

  /// 칸 가운데를 따라 가운데에서 바깥으로 이름을 적어요
  void _name(
    Canvas canvas,
    Offset c,
    double r,
    double angle,
    String name, {
    required bool dark,
  }) {
    final t = TextPainter(
      text: TextSpan(
        text: name,
        style: TossTextStyle.st11(
          color: dark ? Colors.white : AppColors.title,
          weight: TossFontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: r * 0.66);
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(angle);
    t.paint(canvas, Offset(r * 0.88 - t.width, -t.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.names != names;
}

class _PinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(p, Paint()..color = AppColors.title);
  }

  @override
  bool shouldRepaint(_PinPainter old) => false;
}
