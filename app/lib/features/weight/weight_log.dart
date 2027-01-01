import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/repository.dart';
import '../../core/storage/local_store.dart';
import '../../core/time/clock.dart';

/// 하루 몸무게 하나
class WeightEntry {
  const WeightEntry(this.date, this.kg);

  final DateTime date;
  final double kg;
}

/// 적을 수 있는 몸무게인지 (목표 계산과 같은 범위)
bool validWeight(double? kg) => kg != null && kg >= 30 && kg <= 250;

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 몸무게 변화 기록. 건강 정보라 서버로 보내지 않고 이 휴대폰에만, 계정마다 따로 둬요
/// (로그아웃해도 남고, 같은 계정으로 들어오면 다시 보여요. 탈퇴하면 지워요).
class WeightLog extends AsyncNotifier<List<WeightEntry>> {
  LocalStore get _store => ref.read(localStoreProvider);

  Future<String> _key() async =>
      Keys.weightLog(await ref.read(repositoryProvider).accountId() ?? '');

  /// 날짜가 이른 것부터
  @override
  Future<List<WeightEntry>> build() async {
    final j = _store.getJson(await _key()) ?? const <String, dynamic>{};
    return [
      for (final e in j.entries)
        if (DateTime.tryParse(e.key) case final d?)
          WeightEntry(d, (e.value as num).toDouble()),
    ]..sort((a, b) => a.date.compareTo(b.date));
  }

  /// 그날 몸무게를 적어요. 하루에 하나라 다시 적으면 바뀌어요.
  Future<void> put(double kg, {DateTime? date}) async {
    final d = date ?? ref.read(clockProvider)();
    await _write((m) => m[_day(d)] = (kg * 10).round() / 10);
  }

  Future<void> remove(DateTime date) => _write((m) => m.remove(_day(date)));

  Future<void> _write(void Function(Map<String, dynamic>) change) async {
    final key = await _key();
    final m = {...?_store.getJson(key)};
    change(m);
    await _store.setString(key, m.isEmpty ? null : jsonEncode(m));
    ref.invalidateSelf();
    await future;
  }
}

final weightLogProvider = AsyncNotifierProvider<WeightLog, List<WeightEntry>>(
  WeightLog.new,
);
