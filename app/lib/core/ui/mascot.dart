import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

/// 든든이 표정.
/// - basic: 평소 안내
/// - cheer: 시작·만드는 중처럼 힘을 줄 때
/// - proud: 목표를 채웠거나 장보기를 다 했을 때
/// - worried: 목표와 차이가 날 때 (꾸짖지 않고 다음 행동을 권해요)
enum MascotMood { basic, cheer, proud, worried }

/// 대표 캐릭터 "든든이" (2026-12 토스식 리뉴얼).
/// 밥알이 소복한 파란 밥그릇에 주황 머리띠. 테두리 없이 그라데이션과 빛으로 입체감을 내요.
/// 앱 아이콘도 이 그림에서 만들어요 (test/render_icon_test.dart).
/// 장식이라 화면 읽기에서는 빼요.
class Mascot extends StatelessWidget {
  const Mascot({super.key, this.mood = MascotMood.basic, this.size = 120});

  final MascotMood mood;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: MascotPainter(mood)),
      ),
    );
  }
}

/// 200×200 좌표로 그리고 크기에 맞춰 늘려요.
class MascotPainter extends CustomPainter {
  MascotPainter(this.mood, {this.shadow = true});

  final MascotMood mood;

  /// 바닥 그림자 (앱 아이콘에서는 빼요)
  final bool shadow;

  // 그릇
  static const _bowlLight = Color(0xFF6AAAFF);
  static const _bowlMid = TossColors.blue500;
  static const _bowlDeep = Color(0xFF1A56C4);
  static const _bowlInside = Color(0xFF1B4FA8);
  static const _rim = Color(0xFF9CC8FF);
  static const _foot = Color(0xFF1847A3);

  // 밥
  static const _riceTop = Color(0xFFFFFFFF);
  static const _riceMid = Color(0xFFF1F4F8);
  static const _riceEdge = Color(0xFFD7DEE7);
  static const _grainShade = Color(0xFFC9D2DD);

  // 머리띠
  static const _band = Color(0xFFFF9A1F);
  static const _bandLight = Color(0xFFFFC266);
  static const _bandDark = Color(0xFFE86F00);

  // 얼굴
  static const _ink = Color(0xFF1B2230);
  static const _mouth = Color(0xFF3A1E2A);
  static const _tongue = Color(0xFFFF6F86);
  static const _cheek = Color(0xFFFF8FA6);

  /// 그릇 입구 (살짝 위에서 본 타원)
  static const _opening = Rect.fromLTRB(20, 82, 180, 114);

  Paint _fill(Color c) => Paint()
    ..color = c
    ..isAntiAlias = true;

  Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  Paint _radial(
    Offset c,
    double r,
    List<Color> colors, [
    List<double>? stops,
  ]) => Paint()
    ..isAntiAlias = true
    ..shader = RadialGradient(
      colors: colors,
      stops: stops,
    ).createShader(Rect.fromCircle(center: c, radius: r));

  @override
  void paint(Canvas canvas, Size size) {
    // 작게 그릴 때는 밥알 무늬를 빼서 지저분하지 않게 해요.
    final detail = size.width >= 64;
    canvas.save();
    canvas.scale(size.width / 200, size.height / 200);

    if (shadow) _drawShadow(canvas);
    _drawInside(canvas);
    _drawRice(canvas, detail);
    _drawBand(canvas);
    _drawBowl(canvas);
    _drawFace(canvas);
    if (mood == MascotMood.proud) _drawSparkles(canvas);
    if (mood == MascotMood.worried) _drawSweat(canvas);

    canvas.restore();
  }

  void _drawShadow(Canvas canvas) {
    canvas.save();
    canvas.translate(100, 189);
    canvas.scale(1, 0.13);
    canvas.drawCircle(
      Offset.zero,
      62,
      _radial(Offset.zero, 62, const [Color(0x33191F28), Color(0x00191F28)]),
    );
    canvas.restore();
  }

  /// 그릇 안쪽 (밥 뒤로 보이는 어두운 벽)과 뒤쪽 테
  void _drawInside(Canvas canvas) {
    canvas.drawOval(_opening, _fill(_bowlInside));
    canvas.drawOval(_opening, _stroke(_rim, 5));
  }

  /// 큰 타원과 봉우리 넷을 하나로 합친 밥 모양 (윤곽선이 겹치지 않게)
  Path _ricePath() {
    var p = Path()
      ..addOval(
        Rect.fromCenter(
          center: const Offset(100, 100),
          width: 144,
          height: 116,
        ),
      );
    for (final (c, r) in const [
      (Offset(58, 78), 25.0),
      (Offset(86, 54), 27.0),
      (Offset(117, 52), 27.0),
      (Offset(144, 76), 25.0),
    ]) {
      p = Path.combine(
        PathOperation.union,
        p,
        Path()..addOval(Rect.fromCircle(center: c, radius: r)),
      );
    }
    return p;
  }

  void _drawRice(Canvas canvas, bool detail) {
    final rice = _ricePath();
    canvas.save();
    canvas.clipRect(const Rect.fromLTRB(0, 0, 200, 118));
    canvas.drawPath(
      rice,
      _radial(
        const Offset(84, 46),
        110,
        const [_riceTop, _riceMid, _riceEdge],
        const [0, 0.5, 1],
      ),
    );
    canvas.clipPath(rice);
    if (detail) _drawGrains(canvas, rice);
    // 흰 배경에서도 밥 윤곽이 보이게 안쪽 가장자리를 살짝 어둡게
    canvas.drawPath(rice, _stroke(_riceEdge.withValues(alpha: 0.75), 4));
    canvas.restore();
  }

  /// 밥알: 자리마다 같은 모양이 나오게 정해진 난수로 흩어요.
  void _drawGrains(Canvas canvas, Path rice) {
    double h(int i, int j, int k) {
      final v = math.sin(i * 12.9898 + j * 78.233 + k * 37.719) * 43758.5453;
      return v - v.floorToDouble();
    }

    for (var r = 0; r < 12; r++) {
      final y = 30.0 + r * 8.2;
      for (var c = 0; c < 17; c++) {
        final x = 22.0 + c * 9.8 + (r.isOdd ? 4.9 : 0) + (h(r, c, 1) - 0.5) * 4;
        final yy = y + (h(r, c, 2) - 0.5) * 3;
        if (!rice.contains(Offset(x, yy - 2)) ||
            !rice.contains(Offset(x, yy + 3))) {
          continue;
        }
        final a = (h(r, c, 3) - 0.5) * 1.6;
        // 아래·오른쪽일수록 밥알 그늘을 조금 더 진하게
        final depth = ((x - 60) / 120 + (yy - 40) / 80).clamp(0.0, 1.0);
        canvas.save();
        canvas.translate(x, yy);
        canvas.rotate(a);
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(0.5, 1.4), width: 10, height: 6),
          _fill(_grainShade.withValues(alpha: 0.12 + depth * 0.3)),
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: 9 + h(r, c, 4) * 3,
            height: 5.6,
          ),
          _fill(Color.lerp(_riceTop, _riceMid, depth * 0.8)!),
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(-1.6, -1.2),
            width: 4,
            height: 2,
          ),
          _fill(Colors.white.withValues(alpha: 0.7)),
        );
        canvas.restore();
      }
    }
  }

  void _drawBand(Canvas canvas) {
    Path curve(double dy) => Path()
      ..moveTo(34, 86 + dy)
      ..quadraticBezierTo(100, 46 + dy, 156, 80 + dy);

    // 밥에 드리운 그림자
    canvas.drawPath(curve(6), _stroke(const Color(0x14191F28), 15));
    // 꼬리 (매듭 뒤)
    final tailUp = Path()
      ..moveTo(152, 72)
      ..quadraticBezierTo(170, 56, 190, 54)
      ..quadraticBezierTo(194, 60, 191, 66)
      ..quadraticBezierTo(174, 70, 160, 84)
      ..close();
    final tailDown = Path()
      ..moveTo(158, 80)
      ..quadraticBezierTo(178, 80, 190, 90)
      ..quadraticBezierTo(188, 97, 181, 97)
      ..quadraticBezierTo(170, 90, 152, 88)
      ..close();
    canvas.drawPath(tailDown, _fill(_bandDark));
    canvas.drawPath(tailUp, _fill(_band));
    canvas.drawPath(
      Path()
        ..moveTo(160, 68)
        ..quadraticBezierTo(174, 60, 186, 58),
      _stroke(_bandLight.withValues(alpha: 0.8), 2.5),
    );
    // 띠: 바탕 → 아래 그늘 → 위 빛
    canvas.drawPath(curve(0), _stroke(_band, 15));
    canvas.drawPath(curve(4.5), _stroke(_bandDark, 5));
    canvas.drawPath(
      Path()
        ..moveTo(44, 78)
        ..quadraticBezierTo(100, 44, 146, 70),
      _stroke(_bandLight, 3.5),
    );
    // 매듭
    canvas.drawCircle(
      const Offset(155, 80),
      11,
      _radial(
        const Offset(151, 75),
        14,
        const [_bandLight, _band, _bandDark],
        const [0, 0.5, 1],
      ),
    );
  }

  void _drawBowl(Canvas canvas) {
    // 굽
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(100, 176), width: 74, height: 16),
      _fill(_foot),
    );
    final body = Path()
      ..moveTo(20, 98)
      ..cubicTo(20, 150, 58, 176, 100, 176)
      ..cubicTo(142, 176, 180, 150, 180, 98)
      ..arcTo(_opening, 0, math.pi, false)
      ..close();
    canvas.drawPath(
      body,
      _radial(
        const Offset(70, 108),
        120,
        const [_bowlLight, _bowlMid, _bowlDeep],
        const [0, 0.45, 1],
      ),
    );
    canvas.save();
    canvas.clipPath(body);
    // 아래쪽 반사광 (바닥에서 튄 빛)
    canvas.drawPath(
      Path()
        ..moveTo(52, 160)
        ..quadraticBezierTo(100, 182, 150, 158),
      _stroke(const Color(0x335FA0FF), 6),
    );
    // 왼쪽 위 반짝임
    canvas.save();
    canvas.translate(46, 132);
    canvas.rotate(0.35);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 14, height: 34),
      _radial(Offset.zero, 18, [
        Colors.white.withValues(alpha: 0.55),
        Colors.white.withValues(alpha: 0),
      ]),
    );
    canvas.restore();
    canvas.restore();
    // 앞쪽 테
    canvas.drawPath(
      Path()..arcTo(_opening, 0, math.pi, true),
      _stroke(_rim, 5),
    );
    canvas.drawPath(
      Path()..arcTo(_opening.deflate(0.5), 0.35 * math.pi, 0.5 * math.pi, true),
      _stroke(Colors.white.withValues(alpha: 0.55), 2),
    );
  }

  void _drawFace(Canvas canvas) {
    const le = Offset(76, 134);
    const re = Offset(124, 134);

    // 볼 (가장자리가 번지는 볼터치)
    for (final c in const [Offset(54, 150), Offset(146, 150)]) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(1, 0.55);
      canvas.drawCircle(
        Offset.zero,
        16,
        _radial(
          Offset.zero,
          16,
          [_cheek.withValues(alpha: 0.95), _cheek.withValues(alpha: 0)],
          const [0.35, 1],
        ),
      );
      canvas.restore();
    }

    // 눈
    switch (mood) {
      case MascotMood.proud:
        for (final e in [le, re]) {
          canvas.drawPath(
            Path()
              ..moveTo(e.dx - 8, e.dy + 3)
              ..quadraticBezierTo(e.dx, e.dy - 9, e.dx + 8, e.dy + 3),
            _stroke(_ink, 5),
          );
        }
      case MascotMood.worried:
        for (final e in [le, re]) {
          _eye(canvas, e.translate(0, 5), 11, 14);
        }
        canvas.drawPath(
          Path()
            ..moveTo(64, 126)
            ..quadraticBezierTo(72, 124, 82, 119),
          _stroke(_ink, 3.8),
        );
        canvas.drawPath(
          Path()
            ..moveTo(136, 126)
            ..quadraticBezierTo(128, 124, 118, 119),
          _stroke(_ink, 3.8),
        );
      case MascotMood.basic || MascotMood.cheer:
        for (final e in [le, re]) {
          _eye(canvas, e, 13, 17);
        }
    }

    // 입
    switch (mood) {
      case MascotMood.basic:
        canvas.drawPath(
          Path()
            ..moveTo(89, 150)
            ..quadraticBezierTo(100, 160, 111, 150),
          _stroke(_ink, 4.5),
        );
      case MascotMood.cheer || MascotMood.proud:
        final mouth = Path()
          ..moveTo(86, 147)
          ..quadraticBezierTo(100, 144, 114, 147)
          ..quadraticBezierTo(114, 166, 100, 166)
          ..quadraticBezierTo(86, 166, 86, 147)
          ..close();
        canvas.drawPath(mouth, _fill(_mouth));
        canvas.save();
        canvas.clipPath(mouth);
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(100, 167),
            width: 20,
            height: 13,
          ),
          _fill(_tongue),
        );
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(97, 162), width: 6, height: 2.5),
          _fill(Colors.white.withValues(alpha: 0.45)),
        );
        canvas.restore();
      case MascotMood.worried:
        canvas.drawPath(
          Path()
            ..moveTo(88, 157)
            ..quadraticBezierTo(94, 150, 100, 155)
            ..quadraticBezierTo(106, 160, 112, 153),
          _stroke(_ink, 4),
        );
    }
  }

  /// 반짝이는 눈: 큰 빛 하나, 작은 빛 하나
  void _eye(Canvas canvas, Offset c, double w, double h) {
    canvas.drawOval(
      Rect.fromCenter(center: c, width: w, height: h),
      _fill(_ink),
    );
    canvas.drawCircle(
      c.translate(w * 0.2, -h * 0.2),
      w * 0.24,
      _fill(Colors.white),
    );
    canvas.drawCircle(
      c.translate(-w * 0.18, h * 0.24),
      w * 0.1,
      _fill(Colors.white.withValues(alpha: 0.85)),
    );
  }

  void _drawSparkles(Canvas canvas) {
    void star(Offset c, double r) {
      canvas.drawCircle(
        c,
        r * 1.2,
        _radial(c, r * 1.2, [
          TossColors.yellow500.withValues(alpha: 0.35),
          TossColors.yellow500.withValues(alpha: 0),
        ]),
      );
      final p = Path()..moveTo(c.dx, c.dy - r);
      for (final (dx, dy) in const [(1, 0), (0, 1), (-1, 0), (0, -1)]) {
        p.quadraticBezierTo(c.dx, c.dy, c.dx + dx * r, c.dy + dy * r);
      }
      canvas.drawPath(p..close(), _fill(const Color(0xFFFFC83D)));
    }

    star(const Offset(24, 50), 13);
    star(const Offset(186, 128), 9);
    star(const Offset(44, 22), 7);
  }

  void _drawSweat(Canvas canvas) {
    final drop = Path()
      ..moveTo(172, 108)
      ..quadraticBezierTo(162, 124, 165, 131)
      ..quadraticBezierTo(170, 139, 178, 131)
      ..quadraticBezierTo(182, 124, 172, 108)
      ..close();
    canvas.drawPath(
      drop,
      _radial(const Offset(168, 126), 16, const [
        Color(0xFFD6EBFF),
        Color(0xFF7FB6FF),
      ]),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(168, 127), width: 3, height: 6),
      _fill(Colors.white.withValues(alpha: 0.8)),
    );
  }

  @override
  bool shouldRepaint(MascotPainter old) =>
      old.mood != mood || old.shadow != shadow;
}
