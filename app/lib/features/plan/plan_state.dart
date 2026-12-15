import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/storage/local_store.dart';

/// 화면에 보여줄 지금 식단. offline이면 기기에 저장한 사본이에요.
class PlanView {
  const PlanView(this.plan, {this.offline = false});

  final Plan plan;
  final bool offline;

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

  @override
  Future<PlanView?> build() async {
    var id = _store.getString(Keys.currentPlanId);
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

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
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
