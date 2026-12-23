import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/storage/local_store.dart';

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
      final view = PlanView(Plan.fromJson(cachedFirst), syncing: true);
      Future.microtask(() => _refresh(id!, gen));
      return view;
    }
    try {
      if (id == null) {
        final ready = (await _repo.plans()).where((p) => p.status == 'ready');
        if (ready.isEmpty) return null;
        id = ready.first.id;
        await _store.setString(Keys.currentPlanId, id);
      }
      final (plan, raw) = await _repo.plan(id);
      await _store.setJson(Keys.planCache(id), raw);
      return PlanView(plan);
    } on ApiException catch (e) {
      if (e.status == 404) {
        await _store.setString(Keys.currentPlanId, null);
        return null;
      }
      final cached = id == null ? null : _store.getJson(Keys.planCache(id));
      if (e.isOffline && cached != null) {
        return PlanView(Plan.fromJson(cached), offline: true);
      }
      rethrow;
    }
  }

  Future<void> _refresh(String id, int gen) async {
    bool current() => ref.mounted && gen == _gen;
    try {
      final (plan, raw) = await _repo.plan(id);
      await _store.setJson(Keys.planCache(id), raw);
      if (current()) state = AsyncData(PlanView(plan));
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

  /// 다른 식단(저장한 식단, 새로 만든 식단)으로 바꿔요.
  Future<void> select(String planId) async {
    await _store.setString(Keys.currentPlanId, planId);
    ref.invalidateSelf();
    await future;
  }

  /// 식단을 지워요. 보던 식단이면 남은 식단 중 가장 최근 것을 보여줘요.
  Future<void> delete(String planId) async {
    await _repo.deletePlan(planId);
    await _store.setJson(Keys.planCache(planId), null);
    await _store.setJson(Keys.shoppingCache(planId), null);
    if (_store.getString(Keys.currentPlanId) == planId) {
      await _store.setString(Keys.currentPlanId, null);
      ref.invalidateSelf();
      await future;
    }
  }

  /// 보던 식단이 서버에 없어요 (계정이 바뀌었거나 지운 식단): 버리고 최근 식단을 다시 받아요.
  Future<void> forget() async {
    final id = _store.getString(Keys.currentPlanId) ?? state.value?.plan.id;
    if (id != null) {
      await _store.setJson(Keys.planCache(id), null);
      await _store.setJson(Keys.shoppingCache(id), null);
    }
    await _store.setString(Keys.currentPlanId, null);
    ref.invalidateSelf();
  }

  /// PUT meal, swap 응답으로 하루만 바꿔요.
  void replaceDay(PlanDay day) {
    final v = state.value;
    if (v == null) return;
    final plan = v.plan.withDay(day);
    state = AsyncData(PlanView(plan));
    _cacheLater(plan.id);
  }

  Future<void> _cacheLater(String id) async {
    // 다음 날로 넘어간 단백질도 반영되도록 서버 값으로 다시 받아 저장해요.
    try {
      final (plan, raw) = await _repo.plan(id);
      await _store.setJson(Keys.planCache(id), raw);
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

/// 오늘(또는 식단 첫날) 탭 위치
int initialDayIndex(Plan plan, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  for (var i = 0; i < plan.days.length; i++) {
    final d = plan.days[i].date;
    if (d.year == today.year && d.month == today.month && d.day == today.day) {
      return i;
    }
  }
  return 0;
}
