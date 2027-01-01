import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 기기에 두는 작은 값들: 안내를 봤는지, 마지막 식단 id, 오프라인용 식단·장보기 사본.
/// 토큰은 여기 두지 않아요 (TokenStore 사용).
abstract class LocalStore {
  bool getBool(String key);
  Future<void> setBool(String key, bool value);
  String? getString(String key);
  Future<void> setString(String key, String? value);

  Map<String, dynamic>? getJson(String key) {
    final raw = getString(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } on FormatException {
      return null;
    }
  }

  Future<void> setJson(String key, Map<String, dynamic>? value) =>
      setString(key, value == null ? null : jsonEncode(value));

  Future<void> clearUserData();
}

class Keys {
  static const introSeen = 'intro_seen';
  static const currentPlanId = 'current_plan_id';
  // 다음 식단을 미리 만들었을 때, 아직 안 끝난 앞 식단 id들 ({'ids': [...]})
  static const earlierPlans = 'earlier_plans';
  // 키·몸무게·나이·성별·활동량 (목표 계산용, 기기 안에만. 로그아웃하면 지워요)
  static const bodyInfo = 'body_info';
  // 가입할 때 입맛 고르기를 건너뛰었는지 (다시 묻지 않으려고)
  static const tasteSkipped = 'taste_skipped';
  // 식단표의 "입맛 알려 주기" 카드를 닫았는지
  static const tasteNudgeHidden = 'taste_nudge_hidden';
  // 끼니 기록 알림을 켰는지, 켜자는 안내를 닫았는지
  static const mealReminders = 'meal_reminders';
  static const reminderAsked = 'reminder_asked';
  // 끼니를 다 기록한 날짜들 (연속 기록 계산용, 날짜만)
  static const recordDays = 'record_days';
  // 쉬운 요리 위주를 껐는지 (기본은 켜짐. 새 식단 만들기의 처음 값)
  static const easyCookingOff = 'easy_cooking_off';
  // 평일 점심은 도시락 (처음 식단 만들 때 고르고, 나중에 바꿀 수 있어요)
  static const lunchbox = 'lunchbox';
  // 끼니마다 어떻게 할지: 끼니 이름 → plan(식단에 넣기) / log(먹고 기록) / skip(거의 안 먹어요)
  static const mealModes = 'meal_modes';
  // 든든이 코치 버튼 말풍선을 한 번 보여 줬는지
  static const coachTipSeen = 'coach_tip_seen';
  // 식사 시간: 끼니 이름 → '8:30' (직접 고른 것만)
  static const mealTimes = 'meal_times';
  // 몸무게 변화 기록 ({'2027-01-01': 72.5}). 기기 안에만, 계정마다 따로 둬요.
  // 로그아웃해도 남기고 탈퇴·초기화할 때 지워요 (session.dart)
  static const weightPrefix = 'weight_log_';
  static String weightLog(String account) => '$weightPrefix$account';

  /// 로그아웃할 때 남길 것
  static bool keepOnLogout(String key) =>
      key == introSeen || key.startsWith(weightPrefix);

  static String planCache(String id) => 'plan_cache_$id';
  static String shoppingCache(String id) => 'shopping_cache_$id';
}

class PrefsStore extends LocalStore {
  PrefsStore(this._p);

  final SharedPreferences _p;

  @override
  bool getBool(String key) => _p.getBool(key) ?? false;

  @override
  Future<void> setBool(String key, bool value) => _p.setBool(key, value);

  @override
  String? getString(String key) => _p.getString(key);

  @override
  Future<void> setString(String key, String? value) async {
    if (value == null) {
      await _p.remove(key);
    } else {
      await _p.setString(key, value);
    }
  }

  @override
  Future<void> clearUserData() async {
    for (final k in _p.getKeys().toList()) {
      if (!Keys.keepOnLogout(k)) await _p.remove(k);
    }
  }
}

class MemoryStore extends LocalStore {
  final Map<String, Object> _m = {};

  @override
  bool getBool(String key) => _m[key] as bool? ?? false;

  @override
  Future<void> setBool(String key, bool value) async => _m[key] = value;

  @override
  String? getString(String key) => _m[key] as String?;

  @override
  Future<void> setString(String key, String? value) async {
    if (value == null) {
      _m.remove(key);
    } else {
      _m[key] = value;
    }
  }

  @override
  Future<void> clearUserData() async =>
      _m.removeWhere((k, _) => !Keys.keepOnLogout(k));
}

/// main()에서 SharedPreferences를 읽은 뒤 override 해요.
final localStoreProvider = Provider<LocalStore>(
  (ref) => throw UnimplementedError('main에서 override 필요'),
);
