import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

/// 든든이 표정.
/// - basic: 평소 안내
/// - cheer: 시작·만드는 중처럼 힘을 줄 때 (두 팔을 번쩍)
/// - proud: 목표를 채웠거나 장보기를 다 했을 때
/// - worried: 목표와 차이가 날 때 (꾸짖지 않고 다음 행동을 권해요)
enum MascotMood { basic, cheer, proud, worried }

/// 대표 캐릭터 "든든이" (2026-12 통통한 3D 리뉴얼).
/// 밥이 소복한 동글동글 파란 밥그릇에 주황 머리띠, 짧은 팔다리.
/// 테두리 없이 그라데이션·반사광·그늘로 말랑한 입체감을 내요.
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

  // 그릇 (말랑한 파랑)
  static const _bowlLight = Color(0xFF7DB8FF);
  static const _bowlMid = Color(0xFF3B86FF);
  static const _bowlDeep = Color(0xFF1C55C9);
  static const _bowlShade = Color(0xFF173F99);
  static const _bowlInside = Color(0xFF1A4BA6);
  static const _rim = Color(0xFFA9D0FF);
  static const _rimLight = Color(0xFFE3F0FF);

  // 밥
  static const _riceTop = Color(0xFFFFFFFF);
  static const _riceMid = Color(0xFFF3F6FA);
  static const _riceEdge = Color(0xFFD5DDE8);
  static const _grainShade = Color(0xFFC3CDDA);

  // 머리띠
  static const _band = Color(0xFFFF9A1F);
  static const _bandLight = Color(0xFFFFC870);
  static const _bandDark = Color(0xFFE46A00);

  // 얼굴
  static const _ink = Color(0xFF17202E);
  static const _inkLight = Color(0xFF3A4760);
  static const _mouth = Color(0xFF3A1E2A);
  static const _tongue = Color(0xFFFF6F86);
  static const _cheek = Color(0xFFFF8DA4);

  /// 그릇 입구 (살짝 위에서 본 타원)
  static const _opening = Rect.fromLTRB(24, 80, 176, 110);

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

  Paint _blur(Color c, double sigma) => Paint()
    ..color = c
    ..isAntiAlias = true
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);

  @override
  void paint(Canvas canvas, Size size) {
    // 작게 그릴 때는 밥알 무늬와 흐림 효과를 줄여서 지저분하지 않게 해요.
    final detail = size.width >= 64;
    canvas.save();
    canvas.scale(size.width / 200, size.height / 200);

    if (shadow) _drawShadow(canvas);
    _drawFeet(canvas);
    _drawArms(canvas, back: true);
    _drawInside(canvas);
    _drawRice(canvas, detail);
    _drawBand(canvas);
    _drawBowl(canvas, detail);
    _drawArms(canvas, back: false);
    _drawFace(canvas);
    if (mood == MascotMood.proud) _drawSparkles(canvas);
    if (mood == MascotMood.worried) _drawSweat(canvas);

    canvas.restore();
  }

  void _drawShadow(Canvas canvas) {
    canvas.save();
    canvas.translate(100, 190);
    canvas.scale(1, 0.14);
    canvas.drawCircle(
      Offset.zero,
      70,
      _radial(Offset.zero, 70, const [Color(0x38191F28), Color(0x00191F28)]),
    );
    canvas.restore();
  }

  /// 짧고 통통한 발 둘
  void _drawFeet(Canvas canvas) {
    for (final x in const [72.0, 128.0]) {
      final r = Rect.fromCenter(center: Offset(x, 181), width: 34, height: 18);
      canvas.drawOval(
        r,
        _radial(
          Offset(x - 6, 176),
          22,
          const [_bowlMid, _bowlDeep, _bowlShade],
          const [0, 0.6, 1],
        ),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x - 6, 178), width: 10, height: 4),
        _fill(Colors.white.withValues(alpha: 0.35)),
      );
    }
  }

  /// 팔 자리: cheer는 번쩍 든 팔, 나머지는 옆구리에 붙인 팔
  List<(Offset, double)> get _armSpots => switch (mood) {
    MascotMood.cheer => const [(Offset(10, 78), -0.6), (Offset(190, 78), 0.6)],
    MascotMood.worried => const [
      (Offset(14, 146), 0.5),
      (Offset(186, 146), -0.5),
    ],
    _ => const [(Offset(6, 138), 0.3), (Offset(194, 138), -0.3)],
  };

  /// 팔: 올린 팔은 그릇 뒤(밥 옆)에, 내린 팔은 그릇 앞에 그려요.
  void _drawArms(Canvas canvas, {required bool back}) {
    final raised = mood == MascotMood.cheer;
    if (raised != back) return;
    for (final (c, a) in _armSpots) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(a);
      final r = Rect.fromCenter(center: Offset.zero, width: 26, height: 34);
      canvas.drawOval(
        r,
        _radial(
          const Offset(-5, -8),
          26,
          const [_bowlLight, _bowlMid, _bowlDeep],
          const [0, 0.5, 1],
        ),
      );
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(-4, -8), width: 7, height: 10),
        _fill(Colors.white.withValues(alpha: 0.4)),
      );
      canvas.restore();
    }
  }

  /// 그릇 안쪽 (밥 뒤로 보이는 어두운 벽)과 뒤쪽 테
  void _drawInside(Canvas canvas) {
    canvas.drawOval(_opening, _fill(_bowlInside));
    canvas.drawOval(_opening, _stroke(_rim, 6));
  }

  /// 큰 타원과 봉우리 다섯을 하나로 합친 폭신한 밥 모양
  Path _ricePath() {
    var p = Path()
      ..addOval(
        Rect.fromCenter(center: const Offset(100, 98), width: 156, height: 112),
      );
    for (final (c, r) in const [
      (Offset(50, 76), 26.0),
      (Offset(76, 52), 29.0),
      (Offset(101, 42), 29.0),
      (Offset(126, 52), 29.0),
      (Offset(151, 74), 26.0),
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
    canvas.clipRect(const Rect.fromLTRB(0, 0, 200, 116));
    canvas.drawPath(
      rice,
      _radial(
        const Offset(82, 34),
        150,
        const [_riceTop, _riceMid, _riceEdge],
        const [0, 0.45, 1],
      ),
    );
    canvas.clipPath(rice);
    if (detail) _drawGrains(canvas, rice);
    // 테에 닿는 부분 그늘 (밥이 그릇에 담긴 느낌)
    canvas.drawOval(
      _opening.shift(const Offset(0, 4)),
      detail
          ? _blur(_grainShade.withValues(alpha: 0.35), 6)
          : _fill(_grainShade.withValues(alpha: 0.2)),
    );
    // 흰 배경에서도 밥 윤곽이 보이게 가장자리를 살짝 어둡게
    canvas.drawPath(rice, _stroke(_riceEdge.withValues(alpha: 0.8), 4));
    // 위쪽 말랑한 빛
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(84, 34), width: 40, height: 16),
      detail
          ? _blur(Colors.white.withValues(alpha: 0.9), 4)
          : _fill(Colors.white.withValues(alpha: 0.6)),
    );
    canvas.restore();
  }

  /// 밥알: 자리마다 같은 모양이 나오게 정해진 난수로 흩어요.
  void _drawGrains(Canvas canvas, Path rice) {
    double h(int i, int j, int k) {
      final v = math.sin(i * 12.9898 + j * 78.233 + k * 37.719) * 43758.5453;
      return v - v.floorToDouble();
    }

    for (var r = 0; r < 12; r++) {
      final y = 22.0 + r * 8.2;
      for (var c = 0; c < 18; c++) {
        final x = 18.0 + c * 9.8 + (r.isOdd ? 4.9 : 0) + (h(r, c, 1) - 0.5) * 4;
        final yy = y + (h(r, c, 2) - 0.5) * 3;
        if (!rice.contains(Offset(x, yy - 2)) ||
            !rice.contains(Offset(x, yy + 3))) {
          continue;
        }
        final a = (h(r, c, 3) - 0.5) * 1.6;
        final depth = ((x - 60) / 120 + (yy - 30) / 80).clamp(0.0, 1.0);
        canvas.save();
        canvas.translate(x, yy);
        canvas.rotate(a);
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(0.5, 1.4), width: 10, height: 6),
          _fill(_grainShade.withValues(alpha: 0.04 + depth * 0.12)),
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
          _fill(Colors.white.withValues(alpha: 0.75)),
        );
        canvas.restore();
      }
    }
  }

  void _drawBand(Canvas canvas) {
    Path curve(double dy) => Path()
      ..moveTo(30, 84 + dy)
      ..quadraticBezierTo(100, 34 + dy, 160, 76 + dy);

    // 밥에 드리운 그림자
    canvas.drawPath(curve(7), _stroke(const Color(0x16191F28), 17));
    // 꼬리 (매듭 뒤)
    final tailUp = Path()
      ..moveTo(156, 68)
      ..quadraticBezierTo(174, 50, 194, 48)
      ..quadraticBezierTo(198, 55, 195, 62)
      ..quadraticBezierTo(178, 66, 164, 80)
      ..close();
    final tailDown = Path()
      ..moveTo(162, 76)
      ..quadraticBezierTo(182, 76, 194, 88)
      ..quadraticBezierTo(192, 95, 185, 95)
      ..quadraticBezierTo(174, 88, 156, 86)
      ..close();
    canvas.drawPath(tailDown, _fill(_bandDark));
    canvas.drawPath(tailUp, _fill(_band));
    canvas.drawPath(
      Path()
        ..moveTo(164, 64)
        ..quadraticBezierTo(178, 55, 190, 53),
      _stroke(_bandLight.withValues(alpha: 0.85), 2.5),
    );
    // 띠: 바탕 → 아래 그늘 → 위 빛 (튜브처럼)
    canvas.drawPath(curve(0), _stroke(_band, 17));
    canvas.drawPath(curve(5), _stroke(_bandDark, 6));
    canvas.drawPath(
      Path()
        ..moveTo(42, 74)
        ..quadraticBezierTo(100, 32, 150, 64),
      _stroke(_bandLight, 4),
    );
    // 매듭
    canvas.drawCircle(
      const Offset(160, 76),
      12.5,
      _radial(
        const Offset(155, 70),
        16,
        const [_bandLight, _band, _bandDark],
        const [0, 0.5, 1],
      ),
    );
    canvas.drawCircle(
      const Offset(155, 71),
      3,
      _fill(Colors.white.withValues(alpha: 0.6)),
    );
  }

  /// 통통한 몸통: 거의 공처럼 둥근 그릇
  Path _bodyPath() => Path()
    ..moveTo(24, 95)
    ..cubicTo(-2, 116, 4, 184, 100, 184)
    ..cubicTo(196, 184, 202, 116, 176, 95)
    ..arcTo(_opening, 0, math.pi, false)
    ..close();

  void _drawBowl(Canvas canvas, bool detail) {
    final body = _bodyPath();
    canvas.drawPath(
      body,
      _radial(
        const Offset(64, 108),
        140,
        const [_bowlLight, _bowlMid, _bowlDeep, _bowlShade],
        const [0, 0.35, 0.75, 1],
      ),
    );
    canvas.save();
    canvas.clipPath(body);
    if (detail) {
      // 아래쪽 그늘 (바닥에 닿는 쪽이 어둡게)
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(110, 196), width: 190, height: 60),
        _blur(_bowlShade.withValues(alpha: 0.55), 10),
      );
      // 오른쪽 가장자리 반사광 (뒤에서 비치는 빛)
      canvas.drawPath(
        Path()
          ..moveTo(178, 112)
          ..cubicTo(180, 146, 160, 172, 128, 180),
        _blur(_rimLight.withValues(alpha: 0.55), 3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6,
      );
      // 입구 아래 그늘 (테가 살짝 튀어나온 느낌)
      canvas.drawPath(
        Path()
          ..arcTo(_opening.shift(const Offset(0, 6)), 0.1, math.pi - 0.2, true),
        _blur(_bowlShade.withValues(alpha: 0.35), 3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6,
      );
    }
    // 왼쪽 위 큰 광택 (말랑한 플라스틱 느낌)
    canvas.save();
    canvas.translate(32, 130);
    canvas.rotate(0.4);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 18, height: 44),
      _radial(Offset.zero, 24, [
        Colors.white.withValues(alpha: 0.6),
        Colors.white.withValues(alpha: 0),
      ]),
    );
    canvas.restore();
    canvas.drawCircle(
      const Offset(34, 110),
      3.2,
      _fill(Colors.white.withValues(alpha: 0.85)),
    );
    canvas.restore();
    // 앞쪽 테 (두툼하게)
    canvas.drawPath(
      Path()..arcTo(_opening, 0, math.pi, true),
      _stroke(_rim, 6),
    );
    canvas.drawPath(
      Path()..arcTo(_opening.deflate(0.5), 0.4 * math.pi, 0.5 * math.pi, true),
      _stroke(_rimLight.withValues(alpha: 0.9), 2.2),
    );
  }

  void _drawFace(Canvas canvas) {
    const le = Offset(74, 134);
    const re = Offset(126, 134);

    // 볼 (가장자리가 번지는 볼터치)
    for (final c in const [Offset(50, 152), Offset(150, 152)]) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(1, 0.6);
      canvas.drawCircle(
        Offset.zero,
        18,
        _radial(
          Offset.zero,
          18,
          [_cheek.withValues(alpha: 0.95), _cheek.withValues(alpha: 0)],
          const [0.3, 1],
        ),
      );
      canvas.restore();
      canvas.drawCircle(
        c.translate(-4, -3),
        2,
        _fill(Colors.white.withValues(alpha: 0.6)),
      );
    }

    // 눈
    switch (mood) {
      case MascotMood.proud:
        for (final e in [le, re]) {
          canvas.drawPath(
            Path()
              ..moveTo(e.dx - 9, e.dy + 3)
              ..quadraticBezierTo(e.dx, e.dy - 10, e.dx + 9, e.dy + 3),
            _stroke(_ink, 5.5),
          );
        }
      case MascotMood.worried:
        for (final e in [le, re]) {
          _eye(canvas, e.translate(0, 5), 13, 16);
        }
        canvas.drawPath(
          Path()
            ..moveTo(60, 125)
            ..quadraticBezierTo(69, 123, 80, 117),
          _stroke(_ink, 4),
        );
        canvas.drawPath(
          Path()
            ..moveTo(140, 125)
            ..quadraticBezierTo(131, 123, 120, 117),
          _stroke(_ink, 4),
        );
      case MascotMood.basic || MascotMood.cheer:
        for (final e in [le, re]) {
          _eye(canvas, e, 16, 20);
        }
    }

    // 입
    switch (mood) {
      case MascotMood.basic:
        canvas.drawPath(
          Path()
            ..moveTo(88, 152)
            ..quadraticBezierTo(100, 163, 112, 152),
          _stroke(_ink, 5),
        );
      case MascotMood.cheer || MascotMood.proud:
        final mouth = Path()
          ..moveTo(85, 149)
          ..quadraticBezierTo(100, 146, 115, 149)
          ..quadraticBezierTo(115, 170, 100, 170)
          ..quadraticBezierTo(85, 170, 85, 149)
          ..close();
        canvas.drawPath(mouth, _fill(_mouth));
        canvas.save();
        canvas.clipPath(mouth);
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(100, 171),
            width: 22,
            height: 14,
          ),
          _fill(_tongue),
        );
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(96, 166), width: 7, height: 2.6),
          _fill(Colors.white.withValues(alpha: 0.45)),
        );
        canvas.restore();
      case MascotMood.worried:
        canvas.drawPath(
          Path()
            ..moveTo(87, 160)
            ..quadraticBezierTo(93, 152, 100, 157)
            ..quadraticBezierTo(107, 162, 113, 155),
          _stroke(_ink, 4.5),
        );
    }
  }

  /// 반짝이는 동그란 눈: 아래가 살짝 밝은 그라데이션에 빛 둘
  void _eye(Canvas canvas, Offset c, double w, double h) {
    canvas.drawOval(
      Rect.fromCenter(center: c, width: w, height: h),
      Paint()
        ..isAntiAlias = true
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_ink, _ink, _inkLight],
          stops: [0, 0.55, 1],
        ).createShader(Rect.fromCenter(center: c, width: w, height: h)),
    );
    canvas.drawCircle(
      c.translate(w * 0.18, -h * 0.2),
      w * 0.26,
      _fill(Colors.white),
    );
    canvas.drawCircle(
      c.translate(-w * 0.18, h * 0.24),
      w * 0.11,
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

    star(const Offset(20, 46), 13);
    star(const Offset(190, 118), 9);
    star(const Offset(40, 18), 7);
  }

  void _drawSweat(Canvas canvas) {
    final drop = Path()
      ..moveTo(170, 102)
      ..quadraticBezierTo(160, 118, 163, 125)
      ..quadraticBezierTo(168, 133, 176, 125)
      ..quadraticBezierTo(180, 118, 170, 102)
      ..close();
    canvas.drawPath(
      drop,
      _radial(const Offset(166, 120), 16, const [
        Color(0xFFD6EBFF),
        Color(0xFF7FB6FF),
      ]),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(166, 121), width: 3, height: 6),
      _fill(Colors.white.withValues(alpha: 0.8)),
    );
  }

  @override
  bool shouldRepaint(MascotPainter old) =>
      old.mood != mood || old.shadow != shadow;
}
