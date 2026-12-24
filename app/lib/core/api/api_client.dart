import 'dart:async';

import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/token_store.dart';

/// 서버 주소. `--dart-define=API_BASE_URL=https://...`로 바꿀 수 있어요.
/// 값이 없으면 로컬 개발 주소를 써요 (Android 에뮬레이터는 10.0.2.2가 PC의 localhost).
String resolveApiBaseUrl() {
  const fromEnv = String.fromEnvironment('API_BASE_URL');
  if (fromEnv.isNotEmpty) return fromEnv;
  return Platform.isAndroid ? 'http://10.0.2.2:8000' : 'http://localhost:8000';
}

/// 서버 오류 응답 {"error": {"code", "message"}}을 담아요.
class ApiException implements Exception {
  const ApiException(this.status, this.code, this.message);

  final int status;
  final String code;
  final String message;

  bool get isOffline => code == 'offline';

  @override
  String toString() => message;
}

ApiException toApiException(Object error) {
  if (error is ApiException) return error;
  if (error is DioException) {
    final inner = error.error;
    if (inner is ApiException) return inner;
    final res = error.response;
    if (res != null) return _fromResponse(res);
    return const ApiException(0, 'offline', '서버에 연결할 수 없어요. 인터넷 연결을 확인해 주세요.');
  }
  return ApiException(0, 'unknown', '$error');
}

ApiException _fromResponse(Response<dynamic> res) {
  final body = res.data;
  if (body is Map && body['error'] is Map) {
    final e = body['error'] as Map;
    return ApiException(
      res.statusCode ?? 0,
      e['code'] as String? ?? 'error',
      e['message'] as String? ?? '문제가 생겼어요.',
    );
  }
  return ApiException(
    res.statusCode ?? 0,
    'error',
    '문제가 생겼어요 (${res.statusCode}).',
  );
}

/// 앱은 우리 서버만 불러요. 비밀값(API 키 등)은 앱에 넣지 않아요.
final dioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      baseUrl: resolveApiBaseUrl(),
      // Render 서버는 한동안 안 쓰면 잠들고, 깨어나는 데 30~60초 걸려요.
      // 그동안 첫 요청이 끊기지 않게 넉넉히 기다려요.
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 90),
      // 503(DB 연결 안 됨)도 응답 본문을 읽을 수 있게 예외로 바꾸지 않아요.
      validateStatus: (status) => status != null && status < 600,
    ),
  );
});

/// 서버에 없는(다른 계정이거나 지운) 식단을 부르면 알려요. 앱이 보던 식단을 버리고 다시 받아요.
final planGoneEvents = StreamController<void>.broadcast();

/// 로그인한 뒤 쓰는 클라이언트: 토큰을 붙이고, 401이면 한 번 새 토큰으로 다시 보내요.
class Api {
  Api(this._dio, this._tokens);

  final Dio _dio;
  final TokenStore _tokens;
  Future<bool>? _refreshing;

  /// 새 토큰도 못 받으면(로그인 만료) 불러요. 라우터가 로그인 화면으로 보내요.
  void Function()? onSessionExpired;

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send('GET', path, query: query);

  Future<dynamic> post(String path, [Object? body]) =>
      _send('POST', path, body: body);

  Future<dynamic> put(String path, Object? body) =>
      _send('PUT', path, body: body);

  Future<dynamic> patch(String path, Object? body) =>
      _send('PATCH', path, body: body);

  Future<dynamic> delete(String path) => _send('DELETE', path);

  /// 로그인 전 요청 (토큰 없음)
  Future<dynamic> postPublic(String path, Object? body) async {
    final res = await _request('POST', path, body: body, token: null);
    return _unwrap(res);
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
  }) async {
    var res = await _request(
      method,
      path,
      query: query,
      body: body,
      token: await _tokens.accessToken(),
    );
    if (res.statusCode == 401) {
      // 새 토큰을 못 받은 까닭이 서버·인터넷이면 여기서 offline 오류로 끝나요 (로그인은 그대로).
      if (await _refresh()) {
        res = await _request(
          method,
          path,
          query: query,
          body: body,
          token: await _tokens.accessToken(),
        );
      } else {
        onSessionExpired?.call();
      }
    }
    if (res.statusCode == 404 &&
        path.startsWith('/plans/') &&
        _fromResponse(res).message.startsWith('식단을 찾을 수')) {
      planGoneEvents.add(null);
    }
    return _unwrap(res);
  }

  Future<Response<dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    required String? token,
  }) async {
    try {
      return await _dio.request<dynamic>(
        '/v1$path',
        queryParameters: query,
        data: body,
        options: Options(
          method: method,
          headers: {'Authorization': ?(token == null ? null : 'Bearer $token')},
        ),
      );
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  dynamic _unwrap(Response<dynamic> res) {
    final status = res.statusCode ?? 0;
    if (status >= 200 && status < 300) return res.data;
    throw _fromResponse(res);
  }

  /// 동시에 여러 요청이 401을 받아도 새 토큰은 한 번만 받아요.
  Future<bool> _refresh() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  /// 새 토큰을 받았으면 true, 서버가 로그인이 끝났다고 했으면(401) false.
  /// 서버가 깨어나는 중(502·503)이거나 인터넷이 끊겼으면 로그아웃하지 않고 offline 오류를 던져요.
  Future<bool> _doRefresh() async {
    final refresh = await _tokens.refreshToken();
    if (refresh == null) return false;
    final res = await _request(
      'POST',
      '/auth/refresh',
      body: {'refresh_token': refresh},
      token: null,
    );
    if (res.statusCode == 401) {
      await _tokens.clear();
      return false;
    }
    final data = res.data;
    if (res.statusCode != 200 || data is! Map) {
      throw const ApiException(0, 'offline', '서버에 연결할 수 없어요. 잠시 뒤 다시 해 주세요.');
    }
    await _tokens.save(
      data['access_token'] as String,
      data['refresh_token'] as String,
    );
    return true;
  }
}

final apiProvider = Provider<Api>(
  (ref) => Api(ref.watch(dioProvider), ref.watch(tokenStoreProvider)),
);
