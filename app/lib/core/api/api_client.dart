import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 서버 주소. `--dart-define=API_BASE_URL=https://...`로 바꿀 수 있어요.
/// 값이 없으면 로컬 개발 주소를 써요 (Android 에뮬레이터는 10.0.2.2가 PC의 localhost).
String resolveApiBaseUrl() {
  const fromEnv = String.fromEnvironment('API_BASE_URL');
  if (fromEnv.isNotEmpty) return fromEnv;
  return Platform.isAndroid ? 'http://10.0.2.2:8000' : 'http://localhost:8000';
}

/// 앱은 우리 서버만 불러요. 비밀값(API 키 등)은 앱에 넣지 않아요.
final dioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      baseUrl: resolveApiBaseUrl(),
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 10),
      // 503(DB 연결 안 됨)도 응답 본문을 읽을 수 있게 예외로 바꾸지 않아요.
      validateStatus: (status) => status != null && status < 600,
    ),
  );
});
