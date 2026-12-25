import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/core/api/repository.dart';
import 'package:mealplan/core/models/models.dart';
import 'package:mealplan/features/diary/photo_add.dart';
import 'package:mealplan/features/diary/share_card.dart';
import 'package:mealplan/features/plan/meal_edit_screen.dart';
import 'package:mealplan/features/plan/meal_photos.dart';

import 'support/fakes.dart';

const _mascot = 'assets/mascot/basic.png';
const _n = Nutrition(kcal: 500, proteinG: 30, carbG: 60, fatG: 12);

MealPhoto _p(int id, DateTime d, {String label = '점심', int hour = 12}) =>
    MealPhoto(
      id: id,
      date: d,
      label: label,
      takenAt: DateTime(d.year, d.month, d.day, hour),
      names: const ['감자조림', '현미밥'],
      totals: _n,
      path: _mascot,
    );

EatenOption _o(String group, String name) => EatenOption(
  group: group,
  dishId: null,
  name: name,
  maker: null,
  perServing: _n,
  servingG: null,
);

/// 앞 검색이 뒤 검색보다 늦게 와요
class _SlowSearch extends FakeRepository {
  final asked = <String, Completer<List<EatenOption>>>{};

  @override
  Future<List<EatenOption>> searchEaten(String q) =>
      (asked[q] = Completer()).future;
}

void main() {
  test('이어서 기록한 날: 오늘 아직 안 남겼으면 어제까지로 세요', () {
    final now = DateTime(2026, 12, 25, 9);
    final days = [
      for (final d in [24, 23, 22, 20]) _p(d, DateTime(2026, 12, d)),
    ];
    expect(photoStreak(days, now), 3);
    expect(photoStreak([_p(25, DateTime(2026, 12, 25)), ...days], now), 4);
    expect(photoStreak(days, DateTime(2026, 12, 26)), 0);
    expect(photoStreak(const [], now), 0);
  });

  test('폰에 저장한 기록을 다시 읽어요', () async {
    final base = await Directory.systemTemp.createTemp('diary');
    addTearDown(() => base.delete(recursive: true));
    final files = DeviceMealPhotos(() async => base);
    expect(await files.all(), isEmpty);
    final path = await files.store(7, XFile(_mascot));
    final photo = _p(
      7,
      DateTime(2026, 12, 25),
    ).copyWith(path: path, memo: '맛있었어요');
    await files.write([photo]);
    final back = (await files.all()).single;
    expect(back.toJson(), photo.toJson());
    expect(back.path, path);
    expect(File(back.path).lengthSync(), File(_mascot).lengthSync());
    // 사진 파일이 사라진 기록은 빼요
    await files.deleteFile(path);
    expect(await files.all(), isEmpty);
  });

  test('같은 끼니에 다시 남기면 바꾸고, 메뉴를 고치면 따라가요', () async {
    final files = FakeMealPhotos(
      saved: [_p(1, DateTime(2026, 12, 14)).copyWith(memo: '메모')],
      file: _mascot,
    );
    final c = ProviderContainer(
      overrides: [mealPhotosProvider.overrideWithValue(files)],
    );
    addTearDown(c.dispose);
    final diary = c.read(mealDiaryProvider.notifier);
    await diary.add(_p(1, DateTime(2026, 12, 14)), XFile(_mascot));
    await diary.add(_p(2, DateTime(2026, 12, 15)), XFile(_mascot));
    var now = c.read(mealDiaryProvider).value!;
    expect(now.map((p) => p.id), [2, 1]); // 최근 것부터
    expect(now.last.memo, '메모');
    expect(files.deleted, hasLength(1));

    final day = PlanDay.fromJson(dayJson('2026-12-14', 0));
    await diary.syncDays([day]);
    now = c.read(mealDiaryProvider).value!;
    final meal = day.meals.firstWhere((m) => m.id == 1);
    expect(now.last.names, meal.items.map((i) => i.name).toList());
    expect(now.last.memo, '메모');

    await diary.remove(1);
    expect(files.saved.map((p) => p.id), [2]);
  });

  test('고를 끼니: 식단표 끼니 먼저, 시각에 맞는 끼니를 골라 둬요', () {
    final day = PlanDay.fromJson(dayJson('2026-12-14', 0));
    final slots = photoSlots(day);
    expect(
      slots.take(day.meals.length).map((s) => s.meal?.id),
      day.meals.map((m) => m.id),
    );
    for (final l in ['아침', '점심', '저녁', '간식']) {
      expect(slots.where((s) => s.label.contains(l)), isNotEmpty, reason: l);
    }
    final lunch = slots[guessSlot(slots, DateTime(2026, 12, 14, 12, 30))];
    expect(lunch.label, contains('점심'));
  });

  test('검색: 다 안 친 낱자는 빼고, 이름이 같은 무리를 먼저 보여줘요', () {
    expect(searchTerm(' 감ㅈ'), '감');
    expect(searchTerm('감자조림 '), '감자조림');
    expect(searchTerm('ㄱ'), '');
    final potato = [_o('processed', '감자조림'), _o('home', '감자조림')];
    expect(eatenGroupOrder(potato, '감자 조림').first, 'home');
    final cola = [_o('home', '콜라비물김치'), _o('processed', '콜라')];
    expect(eatenGroupOrder(cola, '콜라').first, 'processed');
    expect(eatenGroupOrder(cola, '콜').first, 'home');
  });

  testWidgets('검색: 늦게 온 앞 글자의 답은 버려요', (tester) async {
    final repo = _SlowSearch();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: Scaffold(body: EatenSearchSheet())),
      ),
    );
    Future<void> type(String q) async {
      await tester.enterText(find.byType(TextField), q);
      await tester.pump(const Duration(milliseconds: 250));
    }

    await type('감자');
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await type('감자조ㄹ');
    await type('감자조림');
    expect(repo.asked.keys, ['감자', '감자조', '감자조림']);
    repo.asked['감자조림']!.complete([_o('home', '감자조림')]);
    await tester.pump();
    repo.asked['감자']!.complete([_o('home', '찐 감자')]);
    repo.asked['감자조']!.complete([]);
    await tester.pump();
    expect(find.widgetWithText(ListTile, '감자조림'), findsOneWidget);
    expect(find.text('찐 감자'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('기록 탭: 모은 사진을 보고, 크게 보고, 공유 그림을 만들어요', (tester) async {
    final photos = FakeMealPhotos(
      saved: [
        _p(1, DateTime(2026, 12, 14), label: '아침', hour: 8),
        _p(2, DateTime(2026, 12, 14)),
        _p(3, DateTime(2026, 12, 13)),
      ],
      file: _mascot,
    );
    await pumpApp(tester, photos: photos);
    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();
    expect(find.text('3끼'), findsOneWidget);
    expect(find.text('2일'), findsOneWidget);
    await tester.tap(find.text('14일 점심'));
    await tester.pumpAndSettle();
    expect(find.text('감자조림, 현미밥'), findsOneWidget);
    await tester.tap(find.text('공유하기'));
    await tester.pumpAndSettle();
    expect(find.text('12월 14일 월요일 점심'), findsOneWidget);
    await tester.tap(find.text('하루 모아서'));
    await tester.pumpAndSettle();
    expect(find.text('12월 14일 월요일 · 2끼 기록'), findsOneWidget);
    expect(find.text('아침 · 점심'), findsOneWidget);
    expect(find.byType(DiaryShareCard), findsOneWidget);
  });

  testWidgets('끼니 카드에서 사진을 남기면 먹은 걸로 같이 기록해요', (tester) async {
    final photos = FakeMealPhotos(file: _mascot);
    final (repo, _) = await pumpApp(tester, photos: photos);
    await tester.tap(find.text('사진 남기기'));
    // 카메라를 여는 동안 도는 동그라미가 있어서 pumpAndSettle을 못 써요
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // 테스트에는 카메라가 없어서 앨범에서 골라요
    await tester.tap(find.text('앨범'));
    await tester.pumpAndSettle();
    expect(find.text('식단 기록 남기기'), findsOneWidget);
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '든든했어요');
    await tester.tap(find.text('남기기'));
    await tester.pumpAndSettle();
    expect(photos.stored, 1);
    final saved = photos.saved.single;
    expect((saved.label, saved.memo), ('아침', '든든했어요'));
    expect(saved.names, ['현미밥', '닭가슴살 구이']);
    expect(repo.calls.where((c) => c.contains('eaten')), isNotEmpty);
  });

  testWidgets('기록 탭: 사진이 없으면 첫 사진을 권해요', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();
    expect(find.text('첫 사진 남기기'), findsOneWidget);
  });
}
