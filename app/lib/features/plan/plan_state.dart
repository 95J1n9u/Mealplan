import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/storage/local_store.dart';
import '../../core/time/clock.dart';
import 'meal_photos.dart';

/// 화면에 보여줄 지금 식단. offline이면 기기에 저장한 사본이에요.
/// syncing이면 저장한 사본을 먼저 보여 주고 서버에서 새로 받는 중이에요.
class PlanView {
  const PlanView(this.plan, {this.offline = false, this.syncing = false});

  final Plan plan;
  final bool offline;
  final bool syncing;

  Meal? meal(int mealId) {
    for (final d in plan.days) {
      for (final m in d.meals) {
        if (m.id == mealId) return m;
      }
    }
    return null;
  }

  /// 이 끼니가 든 식단 id (다음 식단을 미리 만들었으면 앞 식단일 수 있어요)
  String planIdOfMeal(int mealId) => dayOfMeal(mealId)?.planId ?? plan.id;

  PlanDay? dayOfMeal(int mealId) {
    for (final d in plan.days) {
      if (d.meals.any((m) => m.id == mealId)) return d;
    }
    return null;
  }
}

/// 지금 보고 있는 식단. 없으면 null (아직 식단을 안 만듦).
class CurrentPlan extends AsyncNotifier<PlanView?> {
  LocalStore get _store => ref.read(localStoreProvider);
  Repository get _repo => ref.read(repositoryProvider);

  // 오래된 build의 뒤늦은 응답이 새 상태를 덮지 않게 세요.
  int _gen = 0;

  @override
  Future<PlanView?> build() async {
    var id = _store.getString(Keys.currentPlanId);
    final gen = ++_gen;
    // 서버(Render 무료)가 잠들어 있으면 첫 응답에 30초 넘게 걸려요.
    // 기기에 저장한 식단이 있으면 바로 보여 주고, 뒤에서 새로 받아 바꿔요.
    final cachedFirst = id == null ? null : _store.getJson(Keys.planCache(id));
    if (cachedFirst != null) {
      final plan = await _withEarlier(Plan.fromJson(cachedFirst));
      Future.microtask(() => _refresh(id!, gen));
      return PlanView(plan, syncing: true);
    }
    try {
      if (id == null) {
        final ready = (await _repo.plans()).where((p) => p.status == 'ready');
        if (ready.isEmpty) return null;
        id = ready.first.id;
        await _store.setString(Keys.currentPlanId, id);
      }
      return PlanView(await _withEarlier(await _fetch(id), fetch: true));
    } on ApiException catch (e) {
      if (e.status == 404) {
        await _store.setString(Keys.currentPlanId, null);
        return null;
      }
      final cached = id == null ? null : _store.getJson(Keys.planCache(id));
      if (e.isOffline && cached != null) {
        return PlanView(
          await _withEarlier(Plan.fromJson(cached)),
          offline: true,
        );
      }
      rethrow;
    }
  }

  /// 서버에서 식단을 받아 기기에도 저장해요.
  Future<Plan> _fetch(String id) async {
    final (plan, raw) = await _repo.plan(id);
    await _store.setJson(Keys.planCache(id), raw);
    return plan;
  }

  List<String> get _earlierIds => [
    for (final id
        in (_store.getJson(Keys.earlierPlans)?['ids'] as List?) ?? const [])
      id as String,
  ];

  Future<void> _saveEarlier(List<String> ids) =>
      _store.setJson(Keys.earlierPlans, ids.isEmpty ? null : {'ids': ids});

  /// 다음 식단을 미리 만들었으면, 아직 안 끝난 앞 식단의 오늘부터 남은 날을 앞에 붙여요.
  /// 그래야 오늘 남은 끼니와 알림이 새 식단에 밀려 사라지지 않아요. 다 끝난 식단은 빼요.
  Future<Plan> _withEarlier(Plan plan, {bool fetch = false}) async {
    final ids = _earlierIds;
    // 뒤늦게 온 앞 식단의 응답이면 목록을 건드리지 않아요 (새 식단으로 막 바꾼 참이에요).
    if (ids.isEmpty || plan.id != _store.getString(Keys.currentPlanId)) {
      return plan;
    }
    final now = ref.read(clockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    final days = <DateTime, PlanDay>{};
    final keep = <String>[];
    for (final id in ids) {
      Plan? old;
      if (fetch) {
        try {
          old = await _fetch(id);
        } on ApiException catch (e) {
          if (e.status == 404) continue; // 지운 식단
        }
      }
      if (old == null) {
        final cached = _store.getJson(Keys.planCache(id));
        if (cached != null) old = Plan.fromJson(cached);
      }
      if (old == null) {
        keep.add(id); // 지금은 못 받지만 다음에 다시 받아 봐요
        continue;
      }
      final left = [
        for (final d in old.days)
          if (!d.date.isBefore(today) && d.date.isBefore(plan.startDate)) d,
      ];
      if (left.isEmpty) continue;
      keep.add(id);
      for (final d in left) {
        days[d.date] = d;
      }
    }
    if (keep.length != ids.length) await _saveEarlier(keep);
    if (days.isEmpty) return plan;
    final dates = days.keys.toList()..sort();
    return plan.withDays([for (final d in dates) days[d]!, ...plan.days]);
  }

  Future<void> _refresh(String id, int gen) async {
    bool current() => ref.mounted && gen == _gen;
    try {
      final plan = await _withEarlier(await _fetch(id), fetch: true);
      if (current()) {
        state = AsyncData(PlanView(plan));
        ref.read(mealDiaryProvider.notifier).syncDays(plan.days);
      }
    } on ApiException catch (e) {
      if (!current()) return;
      if (e.status == 404) {
        await _store.setString(Keys.currentPlanId, null);
        await _store.setJson(Keys.planCache(id), null);
        state = const AsyncData(null);
        return;
      }
      final v = state.value;
      if (v != null) {
        state = AsyncData(PlanView(v.plan, offline: e.isOffline));
      }
    }
  }

  /// 저장한 다른 식단으로 바꿔요.
  Future<void> select(String planId) async {
    await _saveEarlier(const []);
    await _show(planId);
  }

  /// 새로 만든 식단을 보여줘요. 지금 식단이 아직 안 끝났으면 남은 날을 앞에 이어 붙여요.
  /// 이어 붙였으면 true.
  Future<bool> selectNew(String planId) async {
    final now = state.value?.plan;
    await _store.setString(Keys.currentPlanId, planId);
    await _saveEarlier([
      for (final id in {...?now?.earlierPlanIds, ?now?.id})
        if (id != planId) id,
    ]);
    await _show(planId);
    return state.value?.plan.earlierPlanIds.isNotEmpty ?? false;
  }

  Future<void> _show(String planId) async {
    await _store.setString(Keys.currentPlanId, planId);
    ref.invalidateSelf();
    await future;
  }

  /// 식단을 지워요. 보던 식단이면 남은 식단 중 가장 최근 것을 보여줘요.
  Future<void> delete(String planId) async {
    await _repo.deletePlan(planId);
    await _store.setJson(Keys.planCache(planId), null);
    await _store.setJson(Keys.shoppingCache(planId), null);
    final earlier = _earlierIds;
    if (_store.getString(Keys.currentPlanId) == planId) {
      // 앞에 붙은 식단이 있으면 그 식단으로 돌아가요.
      await _store.setString(
        Keys.currentPlanId,
        earlier.isEmpty ? null : earlier.removeLast(),
      );
    } else if (!earlier.remove(planId)) {
      return;
    }
    await _saveEarlier(earlier);
    ref.invalidateSelf();
    await future;
  }

  /// 보던 식단이 서버에 없어요 (계정이 바뀌었거나 지운 식단): 버리고 최근 식단을 다시 받아요.
  Future<void> forget() async {
    final id = _store.getString(Keys.currentPlanId) ?? state.value?.plan.id;
    if (id != null) {
      await _store.setJson(Keys.planCache(id), null);
      await _store.setJson(Keys.shoppingCache(id), null);
    }
    await _store.setString(Keys.currentPlanId, null);
    await _saveEarlier(const []);
    ref.invalidateSelf();
  }

  /// PUT meal, swap 응답으로 하루만 바꿔요.
  void replaceDay(PlanDay day) {
    final v = state.value;
    if (v == null) return;
    final plan = v.plan.withDay(day);
    state = AsyncData(PlanView(plan));
    ref.read(mealDiaryProvider.notifier).syncDays([day]);
    final changed = plan.days
        .firstWhere((d) => d.date == day.date, orElse: () => day)
        .planId;
    _cacheLater(plan.id, changed ?? plan.id);
  }

  Future<void> _cacheLater(String id, String changedId) async {
    // 다음 날로 넘어간 단백질도 반영되도록 서버 값으로 다시 받아 저장해요.
    try {
      await _fetch(changedId);
      final raw = _store.getJson(Keys.planCache(id));
      if (raw == null) return;
      final plan = await _withEarlier(Plan.fromJson(raw));
      if (state.value?.plan.id == id) state = AsyncData(PlanView(plan));
    } on ApiException {
      // 다음에 열 때 다시 받아요.
    }
  }

  /// 당겨서 새로 고치기: 서버에서 다시 받을 때까지 기다려요.
  Future<void> reload() async {
    final id = state.value?.plan.id;
    if (id == null) {
      ref.invalidateSelf();
      await future;
      return;
    }
    await _refresh(id, ++_gen);
  }
}

final currentPlanProvider = AsyncNotifierProvider<CurrentPlan, PlanView?>(
  CurrentPlan.new,
);

/// 처음 보여 줄 날: 오늘. 아직 시작 전이면 첫날, 이미 끝난 식단이면 마지막 날
int initialDayIndex(Plan plan, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  for (var i = 0; i < plan.days.length; i++) {
    final d = plan.days[i].date;
    if (d.year == today.year && d.month == today.month && d.day == today.day) {
      return i;
    }
  }
  final ended = plan.days.isNotEmpty && plan.days.last.date.isBefore(today);
  return ended ? plan.days.length - 1 : 0;
}
