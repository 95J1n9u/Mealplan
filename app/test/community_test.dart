import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealplan/core/api/api_client.dart';
import 'package:mealplan/core/models/community.dart';
import 'package:mealplan/core/ui/text_wrap.dart';
import 'package:mealplan/features/community/community_state.dart';

import 'support/fakes.dart';

Future<FakeRepository> _open(WidgetTester tester, [FakeRepository? r]) async {
  final repo = r ?? FakeRepository();
  await pumpApp(tester, repo: repo);
  await tester.tap(find.text('기록·이야기'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('이야기'));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  test('시간은 짧게 적어요', () {
    final now = DateTime(2026, 12, 14, 9);
    String ago(Duration d) => agoText(now.subtract(d), now);
    expect(ago(const Duration(seconds: 20)), '방금');
    expect(ago(const Duration(minutes: 5)), '5분 전');
    expect(ago(const Duration(hours: 23)), '23시간 전');
    expect(ago(const Duration(days: 6)), '6일 전');
    expect(ago(const Duration(days: 10)), '12월 4일');
    expect(ago(const Duration(days: 400)), startsWith('2025년'));
  });

  testWidgets('글은 별명 없이 읽고, 쓸 때 별명을 정해요', (tester) async {
    final repo = await _open(tester);
    expect(find.text(wrapByWords('두부 안 부서지게 굽는 법')), findsOneWidget);
    await _tap(tester, find.text('동네 맛집'));
    expect(find.text(wrapByWords('두부 안 부서지게 굽는 법')), findsNothing);
    expect(find.text(wrapByWords('든든식당')), findsOneWidget);

    await _tap(tester, find.byTooltip('글쓰기'));
    await _tap(tester, find.text('규칙에 동의하고 시작하기'));
    expect(repo.calls, contains('setNickname:든든한만두5'));

    // 보던 분류(동네 맛집)로 열리고, 지역을 골라야 올릴 수 있어요
    await tester.enterText(find.byType(TextField).at(0), '바다횟집');
    await tester.enterText(find.byType(TextField).at(3), '회가 두툼해요');
    await tester.pumpAndSettle();
    final send = find.widgetWithText(FilledButton, '올리기');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await _tap(tester, find.text('지역 고르기'));
    await _tap(tester, find.text('부산'));
    await _tap(tester, send);
    expect(repo.calls, contains('writePost:place:바다횟집:부산'));
    expect(find.text(wrapByWords('바다횟집')), findsOneWidget);
  });

  testWidgets('올리지 못하면 까닭을 보여 주고 적은 글은 그대로예요', (tester) async {
    await _open(
      tester,
      FakeRepository()
        ..nickname = '감자'
        ..writeError = const ApiException(
          422,
          'validation_error',
          '전화번호나 이메일은 올릴 수 없어요',
        ),
    );
    await _tap(tester, find.byTooltip('글쓰기'));
    await tester.enterText(find.byType(TextField).at(0), '제목');
    await tester.enterText(find.byType(TextField).at(1), '010-1234-5678');
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, '올리기'));
    expect(find.text('전화번호나 이메일은 올릴 수 없어요'), findsOneWidget);
    expect(find.text('010-1234-5678'), findsOneWidget);

    // 쓰던 글은 물어보고 버려요
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(wrapByWords('쓰던 글을 버릴까요?')), findsOneWidget);
    await _tap(tester, find.text('버리기'));
    expect(find.text(wrapByWords('두부 안 부서지게 굽는 법')), findsOneWidget);
  });

  testWidgets('좋아요와 댓글을 남기면 목록 숫자도 바뀌어요', (tester) async {
    final repo = await _open(tester, FakeRepository()..nickname = '감자');
    await _tap(tester, find.text(wrapByWords('두부 안 부서지게 굽는 법')));
    await _tap(tester, find.text('좋아요 0'));
    expect(find.text('좋아요 1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '저도 해 볼게요');
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('댓글 올리기'));
    expect(find.text(wrapByWords('저도 해 볼게요')), findsOneWidget);
    expect(find.text('댓글 2'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('댓글 2개')), findsOneWidget);
    expect(repo.community.last.liked, isTrue);
  });

  testWidgets('신고하거나 차단한 글은 목록에서 사라져요', (tester) async {
    final repo = await _open(tester);
    await _tap(tester, find.text(wrapByWords('두부 안 부서지게 굽는 법')));
    await _tap(tester, find.byTooltip('더 보기'));
    await _tap(tester, find.text('신고하기'));
    await _tap(tester, find.text('광고·도배예요'));
    expect(repo.calls, contains('report:1:null:spam'));
    expect(find.text(wrapByWords('두부 안 부서지게 굽는 법')), findsNothing);

    await _tap(tester, find.text(wrapByWords('든든식당')));
    await _tap(tester, find.byTooltip('더 보기'));
    await _tap(tester, find.text('이 사람 글 안 보기'));
    await _tap(tester, find.text('차단하기'));
    expect(find.text(wrapByWords('든든식당')), findsNothing);
    await _tap(tester, find.byTooltip('더 보기'));
    await _tap(tester, find.text('차단한 사람'));
    await _tap(tester, find.text('차단 풀기'));
    expect(repo.blocked, isEmpty);
  });

  testWidgets('운영자만 신고를 보고 숨겨요', (tester) async {
    final repo = await _open(
      tester,
      FakeRepository()
        ..communityAdmin = true
        ..reported = [
          const ReportedItem(
            postId: 1,
            author: '고소한감자3',
            title: '이상한 글',
            body: '광고 글',
            reasons: {'spam': 2},
            hidden: false,
          ),
        ],
    );
    await _tap(tester, find.byTooltip('더 보기'));
    await _tap(tester, find.text('신고 보기 (운영자)'));
    expect(find.text('광고·도배예요 2명'), findsOneWidget);
    await _tap(tester, find.text('숨기기'));
    expect(repo.calls, contains('admin:hide:1:null'));
    expect(find.text('볼 신고가 없어요'), findsOneWidget);
  });
}
