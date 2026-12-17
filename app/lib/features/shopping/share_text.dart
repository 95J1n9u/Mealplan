import '../../core/models/models.dart';

/// 장보기 목록을 카톡·메모로 보내기 좋은 글로 만들어요. 아직 안 산 것만, 진열대별로 적어요.
String shoppingShareText(ShoppingWeek w, {String? title}) {
  final lines = <String>[title ?? '잇츠플랜 장보기 목록'];
  for (final a in w.aisles) {
    final items = [
      for (final i in a.items)
        if (!i.checked && !i.notNeeded && !i.carried && !i.minor) i,
    ];
    if (items.isEmpty) continue;
    lines
      ..add('')
      ..add('[${a.name}]');
    for (final i in items) {
      lines.add('□ ${i.name} ${i.buyText}');
    }
  }
  final minor = [
    for (final a in w.aisles)
      for (final i in a.items)
        if (!i.checked && !i.notNeeded && !i.carried && i.minor) i.name,
  ];
  if (minor.isNotEmpty) {
    lines
      ..add('')
      ..add('[조금만 써요, 집에 있으면 안 사도 돼요]')
      ..add(minor.join(', '));
  }
  final pantry = [
    for (final i in w.pantry)
      if (!i.checked) i.name,
  ];
  if (pantry.isNotEmpty) {
    lines
      ..add('')
      ..add('[집에 있는지 확인]')
      ..add(pantry.join(', '));
  }
  if (lines.length == 1) lines.add('다 샀어요!');
  return lines.join('\n');
}
