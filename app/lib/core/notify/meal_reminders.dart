import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:ui' show DartPluginRegistrant;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../api/api_client.dart';
import '../api/repository.dart';
import '../auth/token_store.dart';
import '../models/models.dart';
import '../storage/local_store.dart';
import 'meal_times.dart';

/// 끼니 기록 알림: 끼니마다 한 번, 알림의 버튼으로 앱을 열지 않고 바로 기록해요.
/// [먹었어요] [안 먹었어요] [다르게 먹었어요] (먹고 기록 끼니는 [먹은 메뉴 고르기] [안 먹었어요]).
/// 이미 기록한 끼니는 알림을 보내지 않아요 (식단이 바뀔 때마다 다시 예약해요).
/// 알림 글에는 메뉴·목표 숫자 같은 개인 정보를 넣지 않아요 (잠금 화면에 보여서).
abstract class MealReminders {
  /// 켜요. 알림 권한을 못 받으면 false.
  Future<bool> enable();

  Future<void> disable();

  /// 식단에 맞춰 앞으로 3일 알림을 다시 예약해요. 기록한 끼니는 빼요.
  Future<void> sync(Plan plan);

  /// 알림 버튼으로 남긴 기록 중 서버에 못 보낸 것을 보내요. 보낸 게 있으면 true.
  Future<bool> flush();
}

String reminderBody(String label, {required bool logMeal}) {
  final base = logMeal
      ? '$label 드셨나요? 먹은 메뉴만 골라 주세요.'
      : '$label 맛있게 드셨나요? 버튼으로 바로 기록할 수 있어요.';
  // iPhone은 알림을 길게 눌러야 버튼이 보여요.
  return !kIsWeb && Platform.isIOS ? '$base (길게 눌러 기록)' : base;
}

/// 식단 마지막 날 저녁 기록 알림 뒤에 다음 식단을 권해요
const nextPlanBody = '내일부터 먹을 식단이 아직 없어요. 눌러서 남은 재료로 3일 식단을 이어서 만들어요.';
// 끼니 알림 id(1000부터)와 겹치지 않게
const _nextPlanId = 7;

const _channel = 'meal_reminders';
const _catPlanned = 'meal_planned';
const _catLog = 'meal_log';
const actEat = 'eat';
const actSkip = 'skip';
const actOther = 'other';
const _queueKey = 'reminder_queue';

/// 알림을 눌러 앱을 열었을 때 갈 곳 (끼니 고치기 화면 등)
final reminderRoutes = StreamController<String>.broadcast();

int _notifyId(int mealId) => 1000 + mealId % 1000000;

/// 끼니 기록 하나를 서버에 보내요. 못 보내면 ApiException.
typedef RecordSender = Future<void> Function(
  String planId,
  int mealId,
  String state,
);

/// 다시 보내도 소용없는 오류인지 (이미 지운 식단 등). 로그인 시간이 지난 것(401)은
/// 앱을 열면 새 토큰으로 보낼 수 있어서 버리지 않아요.
bool _hopeless(int status) =>
    status >= 400 && status < 500 && !const {401, 408, 429}.contains(status);

/// 앱을 열지 않고 도는 isolate에서 보내요. 여기서는 새 토큰을 받지 않아요
/// (앱과 동시에 받으면 한쪽 로그인이 풀려요). 토큰 시간이 지났으면 앱을 열 때 보내요.
Future<void> _sendInBackground(String planId, int mealId, String state) async {
  final token = await SecureTokenStore().accessToken();
  if (token == null) throw const ApiException(401, 'unauthorized', '');
  try {
    await Dio(
      BaseOptions(
        baseUrl: resolveApiBaseUrl(),
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 60),
        headers: {'Authorization': 'Bearer $token'},
      ),
    ).put<void>('/v1/plans/$planId/meals/$mealId', data: {'state': state});
  } on DioException catch (e) {
    throw toApiException(e);
  }
}

/// 쌓인 기록을 보내요. 하나라도 저장됐으면 true. 못 보낸 기록은 남겨 둬요.
Future<bool> _flushQueue(RecordSender send) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final raw = [...?prefs.getStringList(_queueKey)];
  var sent = false;
  for (final s in raw) {
    final r = jsonDecode(s) as Map<String, dynamic>;
    try {
      await send(
        r['plan'] as String,
        (r['meal'] as num).toInt(),
        r['state'] as String,
      );
      sent = true;
    } on ApiException catch (e) {
      if (!_hopeless(e.status)) continue;
    }
    // 보내는 동안 새로 쌓인 기록을 지우지 않게, 다시 읽고 보낸 것만 빼요.
    await prefs.reload();
    await prefs.setStringList(
      _queueKey,
      [...?prefs.getStringList(_queueKey)]..remove(s),
    );
  }
  return sent;
}

Future<void> _record(NotificationResponse r, RecordSender send) async {
  final payload = r.payload;
  if (payload == null) return;
  final p = jsonDecode(payload) as Map<String, dynamic>;
  final state = switch (r.actionId) {
    actEat => 'eaten',
    actSkip => 'skipped',
    _ => null,
  };
  if (state == null) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  await prefs.setStringList(_queueKey, [
    ...?prefs.getStringList(_queueKey),
    jsonEncode({'plan': p['plan'], 'meal': p['meal'], 'state': state}),
  ]);
  await _flushQueue(send);
}

/// 앱이 꺼져 있거나 뒤에 있을 때 알림 버튼을 누르면 불려요 (따로 도는 isolate).
@pragma('vm:entry-point')
void onReminderBackground(NotificationResponse r) {
  // 따로 도는 isolate에서도 저장소 플러그인을 쓸 수 있게 등록해요.
  DartPluginRegistrant.ensureInitialized();
  unawaited(_record(r, _sendInBackground));
}

String? _routeOf(NotificationResponse r) {
  final payload = r.payload;
  if (payload == null) return null;
  final p = jsonDecode(payload) as Map<String, dynamic>;
  if (p['next'] == true) return '/create?quick=1';
  final meal = p['meal'];
  return switch (r.actionId) {
    actOther => '/meal/$meal/edit',
    null || '' => p['log'] == true ? '/meal/$meal/edit' : '/plan',
    _ => null,
  };
}

class LocalMealReminders implements MealReminders {
  LocalMealReminders(this._send, this._times);

  /// 앱 안에서는 토큰 시간이 지나도 새로 받아 보내는 서버 연결을 써요.
  final RecordSender _send;

  /// 설정에서 고른 식사 시간. 기록 알림은 밥 먹고 한 시간 뒤에 와요.
  final MealTimes Function() _times;
  Future<bool>? _flushing;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
    }
    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(
              _catPlanned,
              actions: [
                DarwinNotificationAction.plain(actEat, '먹었어요'),
                DarwinNotificationAction.plain(actSkip, '안 먹었어요'),
                DarwinNotificationAction.plain(
                  actOther,
                  '다르게 먹었어요',
                  options: {DarwinNotificationActionOption.foreground},
                ),
              ],
            ),
            DarwinNotificationCategory(
              _catLog,
              actions: [
                DarwinNotificationAction.plain(
                  actOther,
                  '먹은 메뉴 고르기',
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(actSkip, '안 먹었어요'),
              ],
            ),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        if (r.actionId == actEat || r.actionId == actSkip) {
          unawaited(_record(r, _send));
          return;
        }
        final route = _routeOf(r);
        if (route != null) reminderRoutes.add(route);
      },
      onDidReceiveBackgroundNotificationResponse: onReminderBackground,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final resp = launch?.notificationResponse;
    if ((launch?.didNotificationLaunchApp ?? false) && resp != null) {
      // 앱이 꺼져 있을 때 누른 알림: 첫 화면이 뜬 뒤에 그 끼니로 가요.
      final route = _routeOf(resp);
      if (route != null) {
        unawaited(
          Future<void>.delayed(
            const Duration(seconds: 1),
            () => reminderRoutes.add(route),
          ),
        );
      }
    }
    _ready = true;
  }

  Future<bool> _askPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  NotificationDetails _details(bool logMeal) => NotificationDetails(
    android: AndroidNotificationDetails(
      _channel,
      '끼니 기록 알림',
      channelDescription: '끼니 뒤에 버튼으로 바로 기록하게 알려 줘요',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      actions: logMeal
          ? const [
              AndroidNotificationAction(
                actOther,
                '먹은 메뉴 고르기',
                showsUserInterface: true,
              ),
              AndroidNotificationAction(actSkip, '안 먹었어요'),
            ]
          : const [
              AndroidNotificationAction(actEat, '먹었어요'),
              AndroidNotificationAction(actSkip, '안 먹었어요'),
              AndroidNotificationAction(
                actOther,
                '다르게 먹었어요',
                showsUserInterface: true,
              ),
            ],
    ),
    iOS: DarwinNotificationDetails(
      categoryIdentifier: logMeal ? _catLog : _catPlanned,
    ),
  );

  @override
  Future<bool> enable() async {
    await _init();
    return _askPermission();
  }

  @override
  Future<void> disable() async {
    await _init();
    await _plugin.cancelAll();
  }

  @override
  Future<void> sync(Plan plan) async {
    await _init();
    await _plugin.cancelAll();
    final now = tz.TZDateTime.now(tz.local);
    final until = now.add(const Duration(days: 3));
    final times = _times();
    for (final d in plan.days) {
      for (final m in d.meals) {
        // 시각을 정해 두지 않은 끼니(간식 등)는 알림을 안 보내요
        final time = times.reminderAt(m.label, d.date);
        if (time == null) continue;
        final logMeal = m.state == 'log' && m.items.isEmpty;
        final open = m.state == 'planned' || m.state == 'locked' || logMeal;
        if (!open) continue;
        final at = tz.TZDateTime(
          tz.local,
          time.year,
          time.month,
          time.day,
          time.hour,
          time.minute,
        );
        if (!at.isAfter(now) || at.isAfter(until)) continue;
        await _plugin.zonedSchedule(
          id: _notifyId(m.id),
          scheduledDate: at,
          notificationDetails: _details(logMeal),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: '잇츠플랜',
          body: reminderBody(m.label, logMeal: logMeal),
          payload: jsonEncode({
            'plan': d.planId ?? plan.id,
            'meal': m.id,
            'log': logMeal,
          }),
        );
      }
    }
    await _scheduleNext(plan, now);
  }

  /// 식단 마지막 날 저녁: 다음 3일 식단을 이어서 만들자고 알려요 (누르면 바로 만들어요).
  Future<void> _scheduleNext(Plan plan, tz.TZDateTime now) async {
    final next = _times().nextPlanAt(plan.days.last.date);
    final at = tz.TZDateTime(
      tz.local,
      next.year,
      next.month,
      next.day,
      next.hour,
      next.minute,
    );
    if (!at.isAfter(now)) return;
    await _plugin.zonedSchedule(
      id: _nextPlanId,
      scheduledDate: at,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel,
          '끼니 기록 알림',
          channelDescription: '끼니 뒤에 버튼으로 바로 기록하게 알려 줘요',
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: '잇츠플랜',
      body: nextPlanBody,
      payload: jsonEncode({'next': true}),
    );
  }

  @override
  Future<bool> flush() =>
      _flushing ??= _flushQueue(_send).whenComplete(() => _flushing = null);
}

final mealRemindersProvider = Provider<MealReminders>(
  (ref) => LocalMealReminders(
    (planId, mealId, state) =>
        ref.read(repositoryProvider).updateMeal(planId, mealId, state: state),
    () => MealTimes.load(ref.read(localStoreProvider)),
  ),
);
