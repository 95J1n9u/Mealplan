/// 그램을 부엌 단위로 적어요: 17g(간장) → "1큰술", 50g(양파) → "1/4개", 70g(식빵) → "2장".
///
/// 서버가 재료마다 단위와 그 단위 하나의 g을 알려줘요. 부엌 단위로 적기 어려운 양이면 null이에요
/// (양파 8g처럼 한 개의 아주 작은 조각. 화면은 그램만 보여줘요).
String? kitchenAmount(double grams, String? unit, double? unitG) {
  if (unit == null || unitG == null || unitG <= 0 || grams <= 0) return null;
  final n = grams / unitG;
  if (unit == '큰술') {
    if (n >= 0.42) return _halves(n, '큰술');
    final tea = n * 3; // 1큰술 = 3작은술
    if (tea >= 0.75) return '1작은술';
    return tea >= 0.3 ? '반 작은술' : '조금';
  }
  // 큰 재료는 나눠 써요 (양파 1/4개, 두부 1/3모)
  if (unitG >= 60) {
    if (n < 0.2) return null;
    if (n >= 1.2) return _halves(n, unit);
    return _nearestPart(n, unit);
  }
  if (n < 0.4) return null;
  if (n < 0.75) return '반 $unit';
  return '${n.round()}$unit';
}

/// 0.5 → 반 큰술, 1.5 → 1큰술 반, 2 → 2큰술
String _halves(double n, String unit) {
  final twice = (n * 2).round();
  final whole = twice ~/ 2;
  if (whole == 0) return '반 $unit';
  return twice.isOdd ? '$whole$unit 반' : '$whole$unit';
}

const _parts = [
  (1 / 4, '1/4'),
  (1 / 3, '1/3'),
  (1 / 2, '반 '),
  (2 / 3, '2/3'),
  (3 / 4, '3/4'),
  (1.0, '1'),
];

String _nearestPart(double n, String unit) {
  final best = _parts.reduce(
    (a, b) => (a.$1 - n).abs() <= (b.$1 - n).abs() ? a : b,
  );
  return '${best.$2}$unit';
}
