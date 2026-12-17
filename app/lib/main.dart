import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/auth/kakao.dart';
import 'core/storage/local_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 글꼴 라이선스(OFL)를 설정 > 만든 곳 > 라이선스 전체 보기에 같이 보여줘요.
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/Pretendard-OFL.txt');
    yield LicenseEntryWithLineBreaks(['Pretendard'], text);
  });
  // 카카오 네이티브 앱 키는 빌드할 때 --dart-define으로 넣어요 (저장소에 두지 않아요).
  if (kakaoNativeAppKey.isNotEmpty) {
    await KakaoSdk.init(nativeAppKey: kakaoNativeAppKey);
  }
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [localStoreProvider.overrideWithValue(PrefsStore(prefs))],
      child: const MealPlanApp(),
    ),
  );
}
