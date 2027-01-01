import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/local_store.dart';

/// 보통 밥 먹는 시각 (끼니 이름 → 시, 분). 설정의 "식사 시간"에서 바꿔요. 이 기기에만 둬요.
const defaultMealTimes = {'아침': (8, 30), '점심': (12, 30), '저녁': (19, 0)};

/// 밥 먹고 이만큼 뒤에 기록 알림을 보내요
const reminderDelay = Duration(hours: 1);

typedef ClockTime = (int hour, int minute);

class MealTimes {
  const MealTimes(this._set);

  factory MealTimes.load(LocalStore store) {
    final set = <String, ClockTime>{};
    for (final e in (store.getJson(Keys.mealTimes) ?? const {}).entries) {
      final p = '${e.value}'.split(':').map(int.tryParse).toList();
      if (p.length == 2 && p[0] != null && p[1] != null) {
        set[e.key] = (p[0]!, p[1]!);
      }
    }
    return MealTimes(set);
  }

  /// 직접 고른 시각만
  final Map<String, ClockTime> _set;

  static List<String> get labels => defaultMealTimes.keys.toList();

  /// 끼니 시각. 간식처럼 정해 둔 시각이 없는 끼니는 null
  ClockTime? of(String label) => _set[label] ?? defaultMealTimes[label];

  /// 직접 고른 시각이 있는지 (식단표에 시각을 적어 줄지)
  ClockTime? chosen(String label) => _set[label];

  Future<void> save(LocalStore store, String label, ClockTime t) =>
      store.setJson(Keys.mealTimes, {
        for (final e in {..._set, label: t}.entries) e.key: clockText(e.value),
      });

  /// 그날 그 끼니의 기록 알림 시각
  DateTime? reminderAt(String label, DateTime day) {
    final t = of(label);
    if (t == null) return null;
    return DateTime(
      day.year,
      day.month,
      day.day,
      t.$1,
      t.$2,
    ).add(reminderDelay);
  }

  /// 식단 마지막 날 다음 식단을 권하는 시각: 저녁 기록 알림 30분 뒤, 늦어도 그날 밤 11시 30분
  DateTime nextPlanAt(DateTime day) {
    final at = reminderAt('저녁', day)!.add(const Duration(minutes: 30));
    final last = DateTime(day.year, day.month, day.day, 23, 30);
    return at.isAfter(last) ? last : at;
  }

  /// 지금 시각에 먹었을 끼니 이름. 밥때에서 2시간 반 넘게 떨어졌으면 간식이에요.
  String labelAt(DateTime now) {
    final minute = now.hour * 60 + now.minute;
    var best = '간식';
    var gap = 151;
    for (final l in labels) {
      final t = of(l)!;
      final d = (minute - (t.$1 * 60 + t.$2)).abs();
      if (d < gap) {
        gap = d;
        best = l;
      }
    }
    return best;
  }
}

/// 이 기기에 저장한 식사 시간. 바꾸면 설정과 식단표가 같이 바뀌어요.
final mealTimesProvider = Provider<MealTimes>(
  (ref) => MealTimes.load(ref.watch(localStoreProvider)),
);

/// 8:30, 12:30, 19:00
String clockText(ClockTime t) => '${t.$1}:${t.$2.toString().padLeft(2, '0')}';
