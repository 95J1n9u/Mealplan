import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 서버 토큰을 기기 안전 저장소(flutter_secure_storage)에 둬요.
abstract class TokenStore {
  Future<String?> accessToken();
  Future<String?> refreshToken();
  Future<void> save(String access, String refresh);
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;
  static const _access = 'access_token';
  static const _refresh = 'refresh_token';

  @override
  Future<String?> accessToken() => _s.read(key: _access);

  @override
  Future<String?> refreshToken() => _s.read(key: _refresh);

  @override
  Future<void> save(String access, String refresh) async {
    await _s.write(key: _access, value: access);
    await _s.write(key: _refresh, value: refresh);
  }

  @override
  Future<void> clear() async {
    await _s.delete(key: _access);
    await _s.delete(key: _refresh);
  }
}

/// 서버 토큰(JWT)에 적힌 계정 번호. 토큰이 없거나 모양이 다르면 null.
String? accountOfToken(String? jwt) {
  final parts = jwt?.split('.') ?? const [];
  if (parts.length != 3) return null;
  try {
    final body = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
    return (jsonDecode(body) as Map<String, dynamic>)['sub'] as String?;
  } catch (_) {
    return null;
  }
}

/// 테스트용 메모리 저장소
class MemoryTokenStore implements TokenStore {
  String? _a;
  String? _r;

  @override
  Future<String?> accessToken() async => _a;

  @override
  Future<String?> refreshToken() async => _r;

  @override
  Future<void> save(String access, String refresh) async {
    _a = access;
    _r = refresh;
  }

  @override
  Future<void> clear() async {
    _a = null;
    _r = null;
  }
}

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());
