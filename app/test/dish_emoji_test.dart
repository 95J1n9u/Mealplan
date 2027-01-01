import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mealplan/core/ui/emoji.dart';
import 'package:mealplan/core/ui/text_wrap.dart';
import 'package:mealplan/features/cook/dish_emoji.dart';

void main() {
  test('메뉴 이름으로 조리법 아이콘을 골라요', () {
    expect(dishEmoji('현미밥'), '🍚');
    expect(dishEmoji('김치볶음밥'), '🍚');
    expect(dishEmoji('연어덮밥'), '🍚');
    expect(dishEmoji('잔치국수'), '🍜');
    expect(dishEmoji('고등어구이'), '🐟');
    expect(dishEmoji('연어 스테이크'), '🐟');
    expect(dishEmoji('된장찌개'), '🍲');
    expect(dishEmoji('소고기 미역국'), '🍲');
    expect(dishEmoji('제육볶음'), '🍳');
    expect(dishEmoji('닭가슴살 구이'), '🍖');
    expect(dishEmoji('삶은 닭가슴살'), '🍖');
    expect(dishEmoji('두부 구이'), '🍳');
    expect(dishEmoji('가지 된장구이'), '🥗');
    expect(dishEmoji('시금치나물'), '🥗');
    expect(dishEmoji('닭가슴살 샌드위치'), '🥪');
    expect(dishEmoji('그릭요거트'), '🍽️');
  });

  test('고를 수 있는 아이콘은 모두 그림 파일이 있어요', () {
    for (final e in ['🍚', '🍜', '🐟', '🍲', '🍳', '🍖', '🥗', '🥪', '🍽️']) {
      expect(
        File('assets/emoji/${emojiKey(e)}.png').existsSync(),
        isTrue,
        reason: e,
      );
    }
  });

  test('한글 문장은 낱말 단위로만 끊고, 끝 낱말은 앞 낱말에 붙여요', () {
    expect(
      wrapByWords('서버로 보내지 않아요.'),
      '서\u2060버\u2060로 보\u2060내\u2060지\u00A0않\u2060아\u2060요\u2060.',
    );
    expect(wrapByWords('한낱말'), '한\u2060낱\u2060말');
  });
}
