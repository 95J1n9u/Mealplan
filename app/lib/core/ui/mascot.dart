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
/// 밥을 소복이 담은 파란 그릇에 주황 머리띠. 굵은 테두리 없이 면과 명암으로만 그려요.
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

  static const _bowl = TossColors.blue500;
  static const _bowlDark = TossColors.blue600;
  static const _rim = TossColors.blue300;
  static const _rice = Color(0xFFEAEEF2);
  static const _riceShade = Color(0xFFDCE1E7);
  static const _band = TossColors.orange500;
  static const _bandDark = TossColors.orange700;
  static const _ink = TossColors.grey900;
  static const _cheek = Color(0xFFFFA8B6);
  static const _tongue = Color(0xFFFF6B7A);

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

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 200);

    if (shadow) {
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(100, 186), width: 104, height: 12),
        _fill(TossColors.grey200),
      );
    }

    _drawRice(canvas);
    _drawBand(canvas);
    _drawBowl(canvas);
    _face(canvas);
    if (mood == MascotMood.proud) _sparkles(canvas);
    if (mood == MascotMood.worried) _sweat(canvas);

    canvas.restore();
  }

  void _drawRice(Canvas canvas) {
    // 소복한 밥: 큰 타원에 몽글몽글한 봉우리를 겹쳐요
    final dome = Path()
      ..addOval(
        Rect.fromCenter(
          center: const Offset(100, 100),
          width: 140,
          height: 112,
        ),
      )
      ..addOval(Rect.fromCircle(center: const Offset(62, 74), radius: 22))
      ..addOval(Rect.fromCircle(center: const Offset(86, 54), radius: 24))
      ..addOval(Rect.fromCircle(center: const Offset(116, 54), radius: 24))
      ..addOval(Rect.fromCircle(center: const Offset(140, 74), radius: 22));
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(0, 0, 200, 100));
    canvas.drawPath(dome, _fill(_rice));
    // 오른쪽 아래 그늘
    canvas.clipPath(dome);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(156, 100), width: 90, height: 90),
      _fill(_riceShade),
    );
    canvas.restore();
    // 밥알 반짝임
    for (final (x, y, a) in const [
      (60.0, 66.0, -0.6),
      (80.0, 42.0, -0.3),
      (104.0, 38.0, 0.1),
      (126.0, 48.0, 0.4),
    ]) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(a);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 10, height: 5.5),
        _fill(Colors.white),
      );
      canvas.restore();
    }
  }

  void _drawBand(Canvas canvas) {
    // 밥 위에 두른 머리띠 (밥 곡선을 따라 휘어요)
    final band = Path()
      ..moveTo(38, 84)
      ..quadraticBezierTo(100, 50, 160, 80);
    canvas.drawPath(band, _stroke(_band, 13));
    // 오른쪽 매듭과 꼬리 두 갈래
    canvas.drawPath(
      Path()
        ..moveTo(152, 76)
        ..quadraticBezierTo(168, 64, 182, 62),
      _stroke(_band, 10),
    );
    canvas.drawPath(
      Path()
        ..moveTo(152, 78)
        ..quadraticBezierTo(170, 78, 180, 88),
      _stroke(_bandDark, 10),
    );
    canvas.drawCircle(const Offset(152, 77), 8.5, _fill(_band));
  }

  void _drawBowl(Canvas canvas) {
    final body = Path()
      ..moveTo(26, 100)
      ..lineTo(174, 100)
      ..cubicTo(174, 146, 142, 174, 100, 174)
      ..cubicTo(58, 174, 26, 146, 26, 100)
      ..close();
    // 굽
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(72, 166, 56, 12),
        const Radius.circular(6),
      ),
      _fill(_bowlDark),
    );
    canvas.drawPath(body, _fill(_bowl));
    // 아래쪽 그늘
    canvas.save();
    canvas.clipPath(body);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(118, 182), width: 190, height: 62),
      _fill(_bowlDark),
    );
    canvas.restore();
    // 그릇 입구 테
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(20, 92, 160, 16),
        const Radius.circular(8),
      ),
      _fill(_rim),
    );
    // 왼쪽 윗부분 빛
    canvas.drawPath(
      Path()
        ..moveTo(40, 120)
        ..quadraticBezierTo(44, 138, 56, 150),
      _stroke(Colors.white.withValues(alpha: 0.35), 6),
    );
  }

  void _face(Canvas canvas) {
    const le = Offset(78, 128);
    const re = Offset(122, 128);
    final ink = _fill(_ink);

    // 볼
    for (final c in const [Offset(60, 142), Offset(140, 142)]) {
      canvas.drawOval(
        Rect.fromCenter(center: c, width: 18, height: 10),
        _fill(_cheek),
      );
    }

    // 눈
    switch (mood) {
      case MascotMood.proud:
        for (final e in [le, re]) {
          canvas.drawPath(
            Path()
              ..moveTo(e.dx - 7, e.dy + 2)
              ..quadraticBezierTo(e.dx, e.dy - 8, e.dx + 7, e.dy + 2),
            _stroke(_ink, 4.5),
          );
        }
      case MascotMood.worried:
        for (final e in [le, re]) {
          canvas.drawOval(
            Rect.fromCenter(center: e.translate(0, 2), width: 9, height: 11),
            ink,
          );
        }
        // 팔자 눈썹
        canvas.drawLine(
          const Offset(70, 116),
          const Offset(84, 110),
          _stroke(_ink, 3.5),
        );
        canvas.drawLine(
          const Offset(130, 116),
          const Offset(116, 110),
          _stroke(_ink, 3.5),
        );
      case MascotMood.basic || MascotMood.cheer:
        for (final e in [le, re]) {
          canvas.drawOval(
            Rect.fromCenter(center: e, width: 11, height: 14),
            ink,
          );
          canvas.drawCircle(e.translate(1.8, -3), 2.2, _fill(Colors.white));
        }
    }

    // 입
    switch (mood) {
      case MascotMood.basic:
        canvas.drawPath(
          Path()
            ..moveTo(91, 142)
            ..quadraticBezierTo(100, 151, 109, 142),
          _stroke(_ink, 4),
        );
      case MascotMood.cheer || MascotMood.proud:
        final mouth = Path()
          ..moveTo(88, 140)
          ..lineTo(112, 140)
          ..quadraticBezierTo(112, 156, 100, 156)
          ..quadraticBezierTo(88, 156, 88, 140)
          ..close();
        canvas.drawPath(mouth, ink);
        canvas.save();
        canvas.clipPath(mouth);
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(100, 157),
            width: 16,
            height: 10,
          ),
          _fill(_tongue),
        );
        canvas.restore();
      case MascotMood.worried:
        canvas.drawPath(
          Path()
            ..moveTo(90, 148)
            ..quadraticBezierTo(95, 143, 100, 147)
            ..quadraticBezierTo(105, 151, 110, 146),
          _stroke(_ink, 3.5),
        );
    }
  }

  void _sparkles(Canvas canvas) {
    void star(Offset c, double r) {
      final p = Path();
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4 - math.pi / 2;
        final rr = i.isEven ? r : r * 0.32;
        final pt = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
        i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(p..close(), _fill(TossColors.yellow500));
    }

    star(const Offset(22, 52), 12);
    star(const Offset(184, 120), 9);
    star(const Offset(40, 24), 6);
  }

  void _sweat(Canvas canvas) {
    final drop = Path()
      ..moveTo(170, 110)
      ..quadraticBezierTo(162, 124, 166, 129)
      ..quadraticBezierTo(170, 134, 175, 129)
      ..quadraticBezierTo(178, 124, 170, 110)
      ..close();
    canvas.drawPath(drop, _fill(TossColors.blue200));
  }

  @override
  bool shouldRepaint(MascotPainter old) =>
      old.mood != mood || old.shadow != shadow;
}
