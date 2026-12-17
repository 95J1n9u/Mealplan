import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// 끼니 기록 알림: 아침·점심·저녁 뒤에 "먹은 걸 기록할까요?"를 매일 보내요.
/// 기록해야 남은 끼니 양을 다시 맞출 수 있어서, 꾸준히 쓰게 돕는 기능이에요.
/// 알림 글에는 개인 정보(목표 숫자, 메뉴)를 넣지 않아요 (잠금 화면에 보여서).
abstract class MealReminders {
  /// 켜요. 알림 권한을 못 받으면 false.
  Future<bool> enable();

  Future<void> disable();
}

/// (알림 번호, 시, 분, 끼니 이름)
const reminderTimes = [(1, 9, 30, '아침'), (2, 13, 30, '점심'), (3, 20, 0, '저녁')];

String reminderBody(String label) =>
    '$label 맛있게 드셨나요? 눌러서 기록하면 남은 끼니 양을 맞춰 드려요.';

class LocalMealReminders implements MealReminders {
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
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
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

  @override
  Future<bool> enable() async {
    await _init();
    if (!await _askPermission()) return false;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'meal_reminders',
        '끼니 기록 알림',
        channelDescription: '끼니 뒤에 먹은 걸 기록하자고 알려 줘요',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(),
    );
    final now = tz.TZDateTime.now(tz.local);
    for (final (id, h, m, label) in reminderTimes) {
      var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, h, m);
      if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: at,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: '잇츠플랜',
        body: reminderBody(label),
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
    return true;
  }

  @override
  Future<void> disable() async {
    await _init();
    for (final (id, _, _, _) in reminderTimes) {
      await _plugin.cancel(id: id);
    }
  }
}

final mealRemindersProvider = Provider<MealReminders>(
  (ref) => LocalMealReminders(),
);
