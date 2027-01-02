import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/core/api/repository.dart';
import 'package:mealplan/core/auth/token_store.dart';
import 'package:mealplan/core/models/models.dart';
import 'package:mealplan/core/ui/text_wrap.dart';
import 'package:mealplan/features/diary/photo_add.dart';
import 'package:mealplan/features/diary/share_card.dart';
import 'package:mealplan/features/plan/eaten_search.dart';
import 'package:mealplan/features/plan/meal_photos.dart';
import 'package:mealplan/features/plan/photo_shrink.dart';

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

/// 끼니 기록이 처음 한 번은 실패해요
class _FailOnce extends FakeRepository {
  bool _failed = false;

  @override
  Future<MealUpdateResult> updateMeal(
    String planId,
    int mealId, {
    required String state,
    List<MealItemInput>? items,
  }) {
    if (!_failed) {
      _failed = true;
      throw Exception('연결 실패');
    }
    return super.updateMeal(planId, mealId, state: state, items: items);
  }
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
    final files = DeviceMealPhotos(
      account: () async => 'a',
      base: () async => base,
    );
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

  test('사진은 계정마다 따로 있어요. 나누기 전 사진은 지금 계정으로 옮겨요', () async {
    final base = await Directory.systemTemp.createTemp('diary');
    addTearDown(() => base.delete(recursive: true));
    // 계정을 나누기 전에 저장한 모양: meal_photos 바로 아래에 목록과 사진
    final old = Directory('${base.path}/meal_photos')..createSync();
    File(_mascot).copySync('${old.path}/7_1.jpg');
    final photo = _p(
      7,
      DateTime(2026, 12, 25),
    ).copyWith(path: '${old.path}/7_1.jpg');
    File('${old.path}/index.json')
        .writeAsStringSync(jsonEncode([photo.toJson()]));

    String? who = 'a';
    final files = DeviceMealPhotos(
      account: () async => who,
      base: () async => base,
    );
    final mine = (await files.all()).single;
    expect(mine.path, '${old.path}/u_a/7_1.jpg');
    expect(File('${old.path}/7_1.jpg').existsSync(), isFalse);
    who = 'b';
    expect(await files.all(), isEmpty);
    await files.write([
      _p(
        8,
        DateTime(2026, 12, 26),
      ).copyWith(path: await files.store(8, XFile(_mascot))),
    ]);
    // 로그아웃하면 아무것도 안 보이고, 저장도 안 돼요
    who = null;
    expect(await files.all(), isEmpty);
    expect(files.store(9, XFile(_mascot)), throwsStateError);
    // 탈퇴: 로그아웃한 뒤에도 그 계정 사진만 지워요
    await files.clearAll('a');
    who = 'a';
    expect(await files.all(), isEmpty);
    who = 'b';
    expect((await files.all()).single.id, 8);
  });

  test('로그인 토큰에서 계정 번호를 읽어요', () {
    final body = base64Url
        .encode(utf8.encode('{"sub":"user-1"}'))
        .replaceAll('=', '');
    expect(accountOfToken('h.$body.s'), 'user-1');
    expect(accountOfToken('abc'), isNull);
    expect(accountOfToken('a.b.c'), isNull);
    expect(accountOfToken(null), isNull);
  });

  test('큰 사진은 줄이고 찍은 정보(위치 등)를 빼요', () async {
    final big = img.Image(width: 3000, height: 1500);
    img.fill(big, color: img.ColorRgb8(200, 80, 40));
    big.exif.imageIfd['Make'] = 'Phone';
    final bytes = img.encodeJpg(big, quality: 95);
    expect(img.decodeJpg(bytes)!.exif.isEmpty, isFalse);
    final small = img.decodeJpg(
      shrink((bytes: bytes, side: keepSide, quality: 85)),
    )!;
    expect((small.width, small.height), (1920, 960));
    expect(small.exif.isEmpty, isTrue);
    // 사진이 아니면 그대로
    final junk = Uint8List.fromList([1, 2, 3]);
    expect(shrink((bytes: junk, side: 100, quality: 85)), junk);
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

  test('식단에 없는 음식의 끼니: 식단표에 없는 이름만, 시각에 맞춰 골라 둬요', () {
    final day = PlanDay.fromJson(dayJson('2026-12-14', 0));
    expect(extraSlots(day).map((s) => s.label), ['간식']);
    final slots = extraSlots(null);
    expect(slots.map((s) => s.label), ['아침', '점심', '저녁', '간식']);
    final lunch = slots[guessSlot(slots, DateTime(2026, 12, 14, 12, 30))];
    expect(lunch.label, '점심');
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
    await tester.tap(find.text('기록·이야기'));
    await tester.pumpAndSettle();
    expect(find.text('이번 달 사진'), findsOneWidget);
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

  /// 앨범에서 사진을 골라 "식단 기록 남기기" 화면까지 가요.
  /// 카메라를 여는 동안 도는 동그라미가 있어서 pumpAndSettle을 못 써요. 테스트에는 카메라가 없어요.
  /// 끼니 카드마다 "사진 넣기"가 있고, 맨 아래에 식단에 없는 음식의 "사진 넣기"가 있어요.
  Future<void> shoot(
    WidgetTester tester, {
    String of = '아침',
    bool down = false,
  }) async {
    if (down) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -1500));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.bySemanticsLabel('$of 사진 넣기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('앨범'));
    await tester.pumpAndSettle();
    expect(find.text('식단 기록 남기기'), findsOneWidget);
  }

  testWidgets('끼니 카드에서 사진 넣기: 식단대로 먹었으면 한 번에 같이 기록해요', (tester) async {
    final photos = FakeMealPhotos(file: _mascot);
    final (repo, _) = await pumpApp(tester, photos: photos);
    await shoot(tester);
    // 고르기 전에는 먹은 걸로 적지 않아요
    expect(repo.calls.where((c) => c.contains('eaten')), isEmpty);
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '든든했어요');
    await tester.tap(find.text('식단대로 먹었어요'));
    await tester.pumpAndSettle();
    expect(photos.stored, 1);
    final saved = photos.saved.single;
    expect((saved.label, saved.memo), ('아침', '든든했어요'));
    expect(saved.names, ['현미밥', '닭가슴살 구이']);
    expect(repo.calls, contains('updateMeal:101:eaten:null'));
    // 넣은 사진은 끼니 카드에 크게 보이고, 기록 탭에도 모여요
    expect(find.bySemanticsLabel('아침 사진 보기'), findsOneWidget);
    await tester.tap(find.text('기록·이야기'));
    await tester.pumpAndSettle();
    expect(find.text('14일 아침'), findsOneWidget);
  });

  testWidgets('끼니 카드에서 사진 넣기: 다르게 먹은 메뉴를 그 자리에서 골라요', (tester) async {
    final photos = FakeMealPhotos(file: _mascot);
    final (repo, _) = await pumpApp(
      tester,
      photos: photos,
      now: DateTime(2026, 12, 14, 19),
    );
    // 앞 끼니를 기록하지 않았어도 저녁 사진을 바로 넣을 수 있어요
    await shoot(tester, of: '저녁', down: true);
    expect(find.text(wrapByWords('식단: 연어 스테이크, 시금치나물')), findsOneWidget);
    await tester.tap(find.text('다르게 먹었어요'));
    await tester.pumpAndSettle();
    // 식단 메뉴 중에 먹은 것은 눌러서 담고, 나머지는 찾아요
    await tester.ensureVisible(find.text('+ 시금치나물'));
    await tester.tap(find.text('+ 시금치나물'));
    await tester.pumpAndSettle();
    expect(find.text('+ 시금치나물'), findsNothing);
    await tester.ensureVisible(find.text('메뉴 검색'));
    await tester.tap(find.text('메뉴 검색'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '샌드위치');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('편의점 샌드위치'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이걸로 기록하기'));
    await tester.pumpAndSettle();
    expect(find.text('식단 기록 남기기'), findsNothing);
    expect(repo.calls.where((c) => c.startsWith('updateMeal')), [
      'updateMeal:103:eaten:2',
    ]);
    // 사진에도 짜 준 메뉴가 아니라 고른 메뉴가 적혀요
    expect(photos.saved.single.id, 103);
    expect(photos.saved.single.names, contains('편의점 샌드위치'));
    expect(photos.saved.single.names, isNot(contains('연어 스테이크')));
  });

  testWidgets('구독: 다르게 먹었어요를 누르면 방금 찍은 사진에서 바로 찾아요', (tester) async {
    final photos = FakeMealPhotos(file: _mascot);
    final repo = FakeRepository()..premium = true;
    await pumpApp(tester, repo: repo, photos: photos);
    await shoot(tester);
    await tester.tap(find.text('다르게 먹었어요').last);
    // 사진 파일을 읽는 진짜 시간이 필요하고, 기다리는 화면의 든든이는 계속 움직여요
    for (var i = 0; i < 20 && find.text('1개 담기').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 300));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }
    await tester.tap(find.text('1개 담기'));
    await tester.pumpAndSettle();
    expect(find.text('햄 샌드위치'), findsOneWidget);
    await tester.tap(find.text('이걸로 기록하기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('updateMeal:101:eaten:1'));
    expect(photos.stored, 1);
  });

  testWidgets('다르게 먹은 메뉴를 못 적으면 화면에 남아 다시 할 수 있어요', (tester) async {
    final photos = FakeMealPhotos(file: _mascot);
    final repo = _FailOnce();
    await pumpApp(tester, repo: repo, photos: photos);
    await shoot(tester);
    await tester.tap(find.text('다르게 먹었어요').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('+ 현미밥'));
    await tester.tap(find.text('+ 현미밥'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이걸로 기록하기'));
    await tester.pumpAndSettle();
    expect(find.text('식단 기록 남기기'), findsOneWidget);
    expect(photos.stored, 0);
    await tester.tap(find.text('이걸로 기록하기'));
    await tester.pumpAndSettle();
    expect(find.text('식단 기록 남기기'), findsNothing);
    expect(photos.stored, 1);
  });

  testWidgets('크게 본 사진에서 먹은 메뉴를 바로 고쳐요', (tester) async {
    final photos = FakeMealPhotos(
      file: _mascot,
      saved: [_p(101, DateTime(2026, 12, 14), label: '아침')],
    );
    await pumpApp(tester, photos: photos);
    await tester.tap(find.text('기록·이야기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Image).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('메뉴 고치기'));
    await tester.pumpAndSettle();
    expect(find.text('실제로 먹은 것'), findsOneWidget);
    // 이미 남긴 사진이 있으면 다시 찍지 않고 그 사진에서 찾아요
    expect(find.text('남긴 사진으로 찾기 (구독)'), findsOneWidget);
  });

  testWidgets('기록 탭: 사진이 없으면 식단표에서 넣게 보내요', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('기록·이야기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('식단표에서 사진 넣기'));
    await tester.pumpAndSettle();
    expect(find.text('제육덮밥'), findsOneWidget);
  });

  testWidgets('기록 탭: 오늘 식단이 없으면 여기서 바로 찍어요', (tester) async {
    final photos = FakeMealPhotos(file: _mascot);
    await pumpApp(
      tester,
      repo: FakeRepository()..hasPlan = false,
      photos: photos,
    );
    await tester.tap(find.text('기록·이야기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('첫 사진 넣기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('앨범'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('점심'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('사진 남기기'));
    await tester.pumpAndSettle();
    expect(photos.saved.single.label, '점심');
  });

  testWidgets('식단에 없는 음식: 사진에서 고른 음식을 하루 합계에 더해요', (tester) async {
    final photos = FakeMealPhotos(file: _mascot);
    final (repo, _) = await pumpApp(tester, photos: photos);
    await shoot(tester, of: '식단에 없는 음식', down: true);
    await tester.tap(find.text('메뉴 검색'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '샌드위치');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('편의점 샌드위치'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이걸로 기록하기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('addExtras:p1:간식:1'));
    expect(photos.saved.single.names, ['편의점 샌드위치']);
    expect(photos.saved.single.totals!.kcal, 200);
    // 식단표에서 빼면 사진 기록에서도 빠져요
    await tester.drag(find.byType(ListView).first, const Offset(0, -1500));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('편의점 샌드위치 빼기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('removeExtra:p1:1'));
    expect(photos.saved.single.names, isEmpty);
    expect(photos.saved.single.totals, isNull);
    // 잘못 뺐으면 되돌려요
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('편의점 샌드위치 빼기'), findsOneWidget);
  });

  testWidgets('식단에 없는 음식: 사진 없이도 더하고, 남은 열량이 줄어요', (tester) async {
    final (repo, _) = await pumpApp(tester);
    expect(find.text('1800 kcal'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -1500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('음식 더하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('메뉴 검색'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '샌드위치');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('편의점 샌드위치'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('하루 합계에 더하기'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('addExtras:p1:간식:1'));
    await tester.drag(find.byType(ListView).first, const Offset(0, 1500));
    await tester.pumpAndSettle();
    expect(find.text('1600 kcal'), findsOneWidget);
  });

  testWidgets('식단에 없는 음식: 고르지 않으면 사진만 남고 식단표 아래에 보여요', (tester) async {
    final photos = FakeMealPhotos(file: _mascot);
    final (repo, _) = await pumpApp(tester, photos: photos);
    await shoot(tester, of: '식단에 없는 음식', down: true);
    // 아침·점심·저녁은 식단표에 있으니 간식이에요
    expect(find.text('12/14 (월) 간식'), findsOneWidget);
    await tester.tap(find.text('사진 남기기'));
    await tester.pumpAndSettle();
    expect(photos.saved.single.id, isNegative);
    expect(repo.calls.where((c) => c.startsWith('updateMeal')), isEmpty);
    expect(repo.calls.where((c) => c.startsWith('addExtras')), isEmpty);
    expect(find.text('식단에 없는 음식'), findsOneWidget);
    expect(find.bySemanticsLabel('간식 사진 보기'), findsOneWidget);
  });
}
