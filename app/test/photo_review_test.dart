import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/core/api/repository.dart';
import 'package:mealplan/features/plan/photo_review_screen.dart';

import 'support/fakes.dart';

// 1×1 투명 PNG
const _png = [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0B,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x60,
  0x00,
  0x02,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x7A,
  0x5E,
  0xAB,
  0x3F,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

void main() {
  testWidgets('사진 분석: 찾은 음식을 AI 양 단계로 담고 합계를 보여줘요', (tester) async {
    final file = File('${Directory.systemTemp.path}/meal_photo_test.png')
      ..writeAsBytesSync(_png);
    // 사진이 화면 너비만큼 커서, 아래 목록까지 보이게 길게 잡아요
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    List<PhotoPick>? got;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(FakeRepository())],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  got = await openPhotoReview(context, XFile(file.path)),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    // 사진 읽기·디코딩은 실제 입출력이라 runAsync로 기다려요
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.text('햄 샌드위치'), findsWidgets);
    expect(find.text('1개 담기'), findsOneWidget);
    // AI가 "많이"를 골랐어요 (1.5인분)
    final chip = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '많이'),
    );
    expect(chip.selected, isTrue);
    await tester.tap(find.text('1개 담기'));
    await tester.pumpAndSettle();
    expect(got, hasLength(1));
    expect(got!.first.portion, 1.5);
    expect(got!.first.label, '햄 샌드위치');
  });
}
