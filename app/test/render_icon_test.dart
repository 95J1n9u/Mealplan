// 든든이 그림을 PNG로 내보내요. 평소 테스트에서는 건너뛰어요.
// 앱 아이콘을 다시 만들 때 (app/에서):
//   RENDER_ICON=1 flutter test test/render_icon_test.dart
//   dart run flutter_launcher_icons
// 미리보기(표정 4개)만 볼 때는 RENDER_ICON=preview:<저장할 폴더>
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mealplan/core/ui/mascot.dart';
import 'package:material_ui/material_ui.dart';

/// 아이콘 배경색 (pubspec의 adaptive_icon_background와 같아요)
const iconBackground = Color(0xFFFFFFFF);

Future<void> _png(
  String path,
  int size,
  void Function(Canvas c, double s) draw,
) async {
  final rec = ui.PictureRecorder();
  draw(Canvas(rec), size.toDouble());
  final img = await rec.endRecording().toImage(size, size);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
}

void _mascot(Canvas c, MascotMood mood, Offset at, double size, bool shadow) {
  c.save();
  c.translate(at.dx, at.dy);
  MascotPainter(mood, shadow: shadow).paint(c, Size.square(size));
  c.restore();
}

void main() {
  final mode = Platform.environment['RENDER_ICON'];

  test('든든이 PNG 만들기', () async {
    if (mode != null && mode.startsWith('preview:')) {
      final dir = mode.substring('preview:'.length);
      await _png('$dir/mascot_moods.png', 1600, (c, s) {
        c.drawRect(Offset.zero & Size(s, s), Paint()..color = Colors.white);
        for (final (i, m) in MascotMood.values.indexed) {
          _mascot(
            c,
            m,
            Offset((i % 2) * 800 + 40, (i ~/ 2) * 800 + 40),
            720,
            true,
          );
        }
      });
      await _png('$dir/icon_preview.png', 1024, (c, s) {
        c.drawRect(Offset.zero & Size(s, s), Paint()..color = iconBackground);
        _mascot(
          c,
          MascotMood.cheer,
          Offset(s * 0.09, s * 0.07),
          s * 0.82,
          false,
        );
      });
      return;
    }
    await _png('assets/icon/icon.png', 1024, (c, s) {
      c.drawRect(Offset.zero & Size(s, s), Paint()..color = iconBackground);
      _mascot(c, MascotMood.cheer, Offset(s * 0.09, s * 0.07), s * 0.82, false);
    });
    // 안드로이드 adaptive 아이콘: 가운데 안전 영역(약 66%) 안에 들어가게 작게
    await _png('assets/icon/icon_foreground.png', 1024, (c, s) {
      _mascot(c, MascotMood.cheer, Offset(s * 0.22, s * 0.21), s * 0.56, false);
    });
  }, skip: mode == null ? '아이콘을 다시 만들 때만 RENDER_ICON=1 로 돌려요' : false);
}
