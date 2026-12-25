import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart' show SharePlus, ShareParams;
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/models/models.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/meal_photos.dart';

/// 공유 그림 크기: 인스타그램 세로 게시물(4:5). 1080×1350px로 뽑아요.
const _cardSize = Size(360, 450);
const _exportScale = 3.0;

/// 공유하기: 만들어질 그림을 먼저 보여주고, 누르면 휴대폰 공유 창(인스타그램, 카카오톡 등)을 열어요.
Future<void> showShareSheet(
  BuildContext context,
  MealPhoto photo,
  List<MealPhoto> all,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _ShareSheet(
    photo: photo,
    // 하루 모아 보기는 먹은 차례대로
    day: [
      for (final p in all)
        if (p.date == photo.date) p,
    ]..sort((a, b) => a.takenAt.compareTo(b.takenAt)),
  ),
);

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.photo, required this.day});

  final MealPhoto photo;
  final List<MealPhoto> day;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _card = GlobalKey();
  bool _wholeDay = false;
  bool _numbers = true;
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final box =
          _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await box.toImage(pixelRatio: _exportScale);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = File(
        '${(await getTemporaryDirectory()).path}/eatsplan_share.png',
      );
      await file.writeAsBytes(png!.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: 'image/png')]),
      );
    } catch (_) {
      if (mounted) showSnack(context, '그림을 만들지 못했어요. 다시 눌러 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = _wholeDay ? widget.day : [widget.photo];
    final hasNumbers = photos.any((p) => p.totals != null);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.day.length > 1) ...[
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('이 끼니만')),
                  ButtonSegment(value: true, label: Text('하루 모아서')),
                ],
                selected: {_wholeDay},
                onSelectionChanged: (s) => setState(() => _wholeDay = s.first),
              ),
              const SizedBox(height: 16),
            ],
            Flexible(
              child: FittedBox(
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.line),
                  ),
                  child: RepaintBoundary(
                    key: _card,
                    child: DiaryShareCard(photos: photos, numbers: _numbers),
                  ),
                ),
              ),
            ),
            if (hasNumbers)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '열량·탄단지 같이 보이기',
                  style: TossTextStyle.t6(color: AppColors.body),
                ),
                value: _numbers,
                onChanged: (v) => setState(() => _numbers = v),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _share,
              icon: const Icon(Icons.ios_share, size: 20),
              label: const Text('인스타그램 등으로 보내기'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 공유용 그림: 위는 사진(하루면 네 장까지 모아서), 아래는 날짜·메뉴·영양
class DiaryShareCard extends StatelessWidget {
  const DiaryShareCard({super.key, required this.photos, this.numbers = true});

  final List<MealPhoto> photos;
  final bool numbers;

  @override
  Widget build(BuildContext context) {
    final first = photos.first;
    final one = photos.length == 1;
    final date =
        '${first.date.month}월 ${first.date.day}일 ${weekdayKo(first.date)}요일';
    final title = one ? '$date ${first.label}' : '$date · ${photos.length}끼 기록';
    final body = one
        ? (first.names.isEmpty ? first.memo : first.names.join(', '))
        : photos.map((p) => p.label).join(' · ');
    // 글자 크기를 키워 쓰는 휴대폰에서도 그림 모양은 같게
    return MediaQuery.withNoTextScaling(
      child: SizedBox.fromSize(
        size: _cardSize,
        child: ColoredBox(
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _photos()),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TossTextStyle.t6(
                              color: AppColors.title,
                              weight: TossFontWeight.bold,
                            ),
                          ),
                          if (body.isNotEmpty)
                            Text(
                              body,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TossTextStyle.st12(color: AppColors.sub),
                            ),
                          if (_sum case final sum? when numbers) ...[
                            const SizedBox(height: 4),
                            MacroLine(sum),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Mascot(mood: MascotMood.proud, size: 36),
                        Text(
                          '잇츠플랜',
                          style: TossTextStyle.st13(
                            color: AppColors.primary,
                            weight: TossFontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Nutrition? get _sum {
    final has = [for (final p in photos) ?p.totals];
    if (has.isEmpty) return null;
    var k = 0.0, p = 0.0, c = 0.0, f = 0.0;
    for (final n in has) {
      k += n.kcal;
      p += n.proteinG;
      c += n.carbG;
      f += n.fatG;
    }
    return Nutrition(kcal: k, proteinG: p, carbG: c, fatG: f);
  }

  Widget _photos() {
    final shown = photos.take(4).toList();
    Widget img(MealPhoto p) => Image.file(
      File(p.path),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: 1080,
      gaplessPlayback: true,
    );
    const gap = SizedBox(width: 3, height: 3);
    Widget row(List<MealPhoto> ps) => Expanded(
      child: Row(
        children: [
          for (final (i, p) in ps.indexed) ...[
            if (i > 0) gap,
            Expanded(child: img(p)),
          ],
        ],
      ),
    );
    return switch (shown.length) {
      1 => img(shown.first),
      2 => Column(children: [row(shown)]),
      _ => Column(
        children: [
          row(shown.sublist(0, shown.length - 2)),
          gap,
          row(shown.sublist(shown.length - 2)),
        ],
      ),
    };
  }
}
