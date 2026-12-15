import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 든든이 표정.
/// - basic: 평소 안내
/// - cheer: 시작·만드는 중처럼 힘을 줄 때
/// - proud: 목표를 채웠거나 장보기를 다 했을 때
/// - worried: 목표와 차이가 날 때 (꾸짖지 않고 다음 행동을 권해요)
enum MascotMood { basic, cheer, proud, worried }

/// 대표 캐릭터 "든든이": 주황 머리띠를 맨 초록 밥그릇.
/// 디자인 시안(200×200 SVG)을 그대로 옮긴 그림이에요. 장식이라 화면 읽기에서는 빼요.
class Mascot extends StatelessWidget {
  const Mascot({super.key, this.mood = MascotMood.basic, this.size = 120});

  final MascotMood mood;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _MascotPainter(mood)),
      ),
    );
  }
}

/// 든든이 + 말풍선. 화면 위쪽 한마디에 써요.
class MascotBubble extends StatelessWidget {
  const MascotBubble({
    super.key,
    required this.message,
    this.mood = MascotMood.basic,
    this.size = 56,
    this.color,
  });

  final String message;
  final MascotMood mood;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
      decoration: BoxDecoration(
        color: color ?? BrandColors.leaf,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Mascot(mood: mood, size: size),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: BrandColors.ink,
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  _MascotPainter(this.mood);

  final MascotMood mood;

  static const _rice = Color(0xFFFFFDF7);
  static const _grain = Color(0xFFE8DFC9);
  static const _cheek = Color(0xFFFFB4A0);
  static const _tongue = Color(0xFFFF8C6B);
  static const _sweat = Color(0xFF7EC8E3);
  static const _star = Color(0xFFFFC93C);
  static const _bowlLine = Color(0xFF3FA672);

  Paint _fill(Color c) => Paint()
    ..style = PaintingStyle.fill
    ..color = c
    ..isAntiAlias = true;

  Paint _stroke(Color c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..color = c
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  void _ellipse(
    Canvas c,
    double cx,
    double cy,
    double rx,
    double ry,
    Paint p, {
    double degrees = 0,
  }) {
    c.save();
    c.translate(cx, cy);
    if (degrees != 0) c.rotate(degrees * 3.141592653589793 / 180);
    c.drawOval(
      Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2),
      p,
    );
    c.restore();
  }

  Path _poly(List<double> xy) {
    final p = Path()..moveTo(xy[0], xy[1]);
    for (var i = 2; i < xy.length; i += 2) {
      p.lineTo(xy[i], xy[i + 1]);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 200);
    const ink = BrandColors.ink;
    final flex = mood == MascotMood.cheer || mood == MascotMood.proud;

    // 그림자
    _ellipse(canvas, 100, 188, 58, 7, _fill(ink.withValues(alpha: 0.12)));

    // 팔: 힘줄 때는 위로, 평소엔 아래로
    final arm = _stroke(ink, 5);
    if (flex) {
      canvas.drawPath(
        Path()
          ..moveTo(30, 132)
          ..cubicTo(12, 128, 8, 108, 14, 94),
        arm,
      );
      canvas.drawPath(
        Path()
          ..moveTo(170, 132)
          ..cubicTo(188, 128, 192, 108, 186, 94),
        arm,
      );
      for (final x in [15.0, 185.0]) {
        canvas.drawCircle(Offset(x, 88), 10, _fill(_rice));
        canvas.drawCircle(Offset(x, 88), 10, arm);
      }
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(28, 130)
          ..cubicTo(16, 136, 14, 148, 20, 154),
        arm,
      );
      canvas.drawPath(
        Path()
          ..moveTo(172, 130)
          ..cubicTo(184, 136, 186, 148, 180, 154),
        arm,
      );
    }

    // 밥
    final rice = Path()
      ..moveTo(32, 104)
      ..cubicTo(32, 44, 168, 44, 168, 104)
      ..close();
    canvas.drawPath(rice, _fill(_rice));
    canvas.drawPath(rice, _stroke(ink, 5));
    _ellipse(canvas, 64, 82, 4, 2.5, _fill(_grain), degrees: -30);
    _ellipse(canvas, 140, 80, 4, 2.5, _fill(_grain), degrees: 30);
    _ellipse(canvas, 102, 58, 4, 2.5, _fill(_grain));

    // 머리띠
    canvas.drawPath(
      Path()
        ..moveTo(44, 76)
        ..quadraticBezierTo(100, 52, 156, 76),
      _stroke(BrandColors.band, 12),
    );
    final tail = _stroke(BrandColors.band, 8);
    canvas.drawLine(const Offset(154, 74), const Offset(176, 62), tail);
    canvas.drawLine(const Offset(154, 76), const Offset(178, 82), tail);

    // 얼굴: 시안보다 12만큼 올려서 입이 그릇 테두리에 가리지 않게 해요
    canvas.save();
    canvas.translate(0, -12);

    // 눈
    final line5 = _stroke(ink, 5);
    if (mood == MascotMood.proud) {
      canvas.drawPath(
        Path()
          ..moveTo(71, 96)
          ..quadraticBezierTo(80, 85, 89, 96),
        line5,
      );
      canvas.drawPath(
        Path()
          ..moveTo(111, 96)
          ..quadraticBezierTo(120, 85, 129, 96),
        line5,
      );
    } else {
      canvas.drawCircle(const Offset(80, 94), 6, _fill(ink));
      canvas.drawCircle(const Offset(120, 94), 6, _fill(ink));
    }
    if (mood == MascotMood.worried) {
      final brow = _stroke(ink, 4);
      canvas.drawLine(const Offset(72, 84), const Offset(88, 88), brow);
      canvas.drawLine(const Offset(128, 84), const Offset(112, 88), brow);
      canvas.drawPath(
        Path()
          ..moveTo(150, 90)
          ..cubicTo(146, 98, 146, 104, 150, 106)
          ..cubicTo(154, 104, 154, 98, 150, 90)
          ..close(),
        _fill(_sweat),
      );
    }

    // 볼
    _ellipse(canvas, 64, 104, 8, 5, _fill(_cheek));
    _ellipse(canvas, 136, 104, 8, 5, _fill(_cheek));

    // 입
    switch (mood) {
      case MascotMood.basic:
        canvas.drawPath(
          Path()
            ..moveTo(90, 102)
            ..quadraticBezierTo(100, 112, 110, 102),
          line5,
        );
      case MascotMood.cheer || MascotMood.proud:
        canvas.drawPath(
          Path()
            ..moveTo(88, 100)
            ..lineTo(112, 100)
            ..quadraticBezierTo(112, 116, 100, 116)
            ..quadraticBezierTo(88, 116, 88, 100)
            ..close(),
          _fill(ink),
        );
        canvas.drawPath(
          Path()
            ..moveTo(93, 110)
            ..quadraticBezierTo(100, 106, 107, 110)
            ..quadraticBezierTo(104, 115, 100, 115)
            ..quadraticBezierTo(96, 115, 93, 110)
            ..close(),
          _fill(_tongue),
        );
      case MascotMood.worried:
        canvas.drawPath(
          Path()
            ..moveTo(90, 108)
            ..quadraticBezierTo(100, 100, 110, 108),
          line5,
        );
    }

    canvas.restore();

    // 그릇
    final bowl = Path()
      ..moveTo(22, 104)
      ..lineTo(178, 104)
      ..cubicTo(178, 150, 146, 178, 100, 178)
      ..cubicTo(54, 178, 22, 150, 22, 104)
      ..close();
    canvas.drawPath(bowl, _fill(BrandColors.bowl));
    canvas.drawPath(bowl, _stroke(ink, 5));
    canvas.drawLine(
      const Offset(40, 124),
      const Offset(160, 124),
      _stroke(_bowlLine, 5),
    );

    // 뿌듯할 때 별
    if (mood == MascotMood.proud) {
      final stars = [
        _poly([
          30,
          40,
          34,
          50,
          44,
          52,
          36,
          58,
          38,
          68,
          30,
          62,
          22,
          68,
          24,
          58,
          16,
          52,
          26,
          50,
        ]),
        _poly([
          168,
          28,
          171,
          35,
          178,
          36,
          172,
          40,
          174,
          47,
          168,
          43,
          162,
          47,
          164,
          40,
          158,
          36,
          165,
          35,
        ]),
      ];
      for (final s in stars) {
        canvas.drawPath(s, _fill(_star));
        canvas.drawPath(s, _stroke(ink, 3));
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MascotPainter old) => old.mood != mood;
}
