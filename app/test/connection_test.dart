import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mealplan/core/api/api_client.dart';
import 'package:mealplan/core/auth/token_store.dart';
import 'package:mealplan/core/notify/meal_reminders.dart';
import 'package:mealplan/core/notify/meal_times.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 로그인 유지와 알림 기록: 진짜 HTTP로 확인해요 (화면 테스트는 네트워크를 막아서 따로 둬요).
void main() {
  // 토큰 시간이 지난 요청은 401, /auth/refresh는 [refresh] 상태로 답하는 서버 (0이면 연결을 끊어요)
  Future<(Api, MemoryTokenStore, List<bool>)> connect(int refresh) async {
    final server = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(() => server.close(force: true));
    server.listen((q) async {
      final res = q.response;
      if (q.uri.path.endsWith('/auth/refresh')) {
        if (refresh == 0) {
          (await res.detachSocket(writeHeaders: false)).destroy();
          return;
        }
        res.statusCode = refresh;
        res.headers.contentType = ContentType.json;
        if (refresh == 200) {
          res.write(jsonEncode({'access_token': 'new', 'refresh_token': 'r2'}));
        }
      } else {
        final ok = q.headers.value('authorization') == 'Bearer new';
        res.statusCode = ok ? 200 : 401;
        res.headers.contentType = ContentType.json;
        if (ok) res.write('[]');
      }
      await res.close();
    });
    final tokens = MemoryTokenStore();
    await tokens.save('old', 'r1');
    final expired = <bool>[];
    final api = Api(
      Dio(
        BaseOptions(
          baseUrl: 'http://127.0.0.1:${server.port}',
          validateStatus: (s) => true,
        ),
      ),
      tokens,
    )..onSessionExpired = () => expired.add(true);
    return (api, tokens, expired);
  }

  for (final status in [502, 503, 0]) {
    test('서버가 깨어나는 중이거나 끊겨도 로그인은 그대로예요 ($status)', () async {
      final (api, tokens, expired) = await connect(status);
      await expectLater(
        api.get('/plans'),
        throwsA(
          isA<ApiException>().having((e) => e.isOffline, 'offline', true),
        ),
      );
      expect(expired, isEmpty);
      expect(await tokens.refreshToken(), 'r1');
    });
  }

  test('로그인이 정말 끝났으면(401) 로그인 화면으로 보내요', () async {
    final (api, tokens, expired) = await connect(401);
    await expectLater(api.get('/plans'), throwsA(isA<ApiException>()));
    expect(expired, [true]);
    expect(await tokens.refreshToken(), isNull);
  });

  test('토큰 시간이 지났으면 새로 받아 이어서 보내요', () async {
    final (api, tokens, expired) = await connect(200);
    expect(await api.get('/plans'), isEmpty);
    expect(expired, isEmpty);
    expect(await tokens.refreshToken(), 'r2');
  });

  group('알림 버튼 기록', () {
    String record(int meal) =>
        jsonEncode({'plan': 'p1', 'meal': meal, 'state': 'eaten'});

    Future<List<String>> queue() async =>
        (await SharedPreferences.getInstance()).getStringList(
          'reminder_queue',
        ) ??
        [];

    test('로그인 시간·서버 문제로 못 보내면 남겨 두고, 지운 식단이면 버려요', () async {
      SharedPreferences.setMockInitialValues({
        'reminder_queue': [record(1), record(2), record(3), record(4)],
      });
      final reminders = LocalMealReminders((plan, meal, state) async {
        final status = {1: 401, 2: 404, 3: 0}[meal];
        if (status != null) throw ApiException(status, 'x', '');
      }, () => const MealTimes({}));
      expect(await reminders.flush(), isTrue);
      expect(await queue(), [record(1), record(3)]);
    });

    test('보내는 동안 새로 누른 기록을 지우지 않아요', () async {
      SharedPreferences.setMockInitialValues({
        'reminder_queue': [record(1)],
      });
      final reminders = LocalMealReminders((plan, meal, state) async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList('reminder_queue', [record(1), record(2)]);
      }, () => const MealTimes({}));
      expect(await reminders.flush(), isTrue);
      expect(await queue(), [record(2)]);
    });
  });
}
