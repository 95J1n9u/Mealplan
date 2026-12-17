import 'package:flutter/services.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';

/// 카카오 네이티브 앱 키. 빌드할 때 --dart-define=KAKAO_NATIVE_APP_KEY=... 로 넣어요.
const kakaoNativeAppKey = String.fromEnvironment('KAKAO_NATIVE_APP_KEY');

/// 사용자가 로그인 창을 닫았을 때
class KakaoLoginCancelled implements Exception {}

/// 카카오 로그인 후 access token을 돌려줘요. 서버가 이 토큰으로 회원번호를 확인해요.
/// 카카오톡이 있으면 카카오톡으로, 없거나 실패하면 카카오 계정(브라우저)으로 로그인해요.
Future<String> kakaoAccessToken() async {
  if (kakaoNativeAppKey.isEmpty) {
    throw StateError('카카오 로그인은 아직 이 앱에 연결되지 않았어요.');
  }
  OAuthToken token;
  try {
    if (await isKakaoTalkInstalled()) {
      try {
        token = await UserApi.instance.loginWithKakaoTalk();
      } on PlatformException catch (e) {
        // 카카오톡 로그인 화면에서 취소했으면 계정 로그인으로 넘어가지 않아요.
        if (e.code == 'CANCELED') throw KakaoLoginCancelled();
        token = await UserApi.instance.loginWithKakaoAccount();
      }
    } else {
      token = await UserApi.instance.loginWithKakaoAccount();
    }
  } on KakaoClientException catch (e) {
    if (e.reason == ClientErrorCause.cancelled) throw KakaoLoginCancelled();
    rethrow;
  } on KakaoAuthException catch (e) {
    if (e.error == AuthErrorCause.accessDenied) throw KakaoLoginCancelled();
    rethrow;
  }
  return token.accessToken;
}
