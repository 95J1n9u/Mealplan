import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// 광고를 불러오지 못했어요 (광고가 없거나 인터넷이 끊김).
class AdUnavailable implements Exception {
  const AdUnavailable();
}

/// 무료 식단을 만들기 전에 보는 보상형 광고.
///
/// [show]는 광고를 끝까지 봐서 보상을 받으면 true를 돌려줘요. [customData]는 서버가 준 표예요.
/// AdMob이 이 표를 서버(/v1/ads/ssv)로 보내서 서버가 시청을 확인해요. 사용자 id는 보내지 않아요.
abstract class RewardedAds {
  Future<bool> show({required String customData});
}

class AdMobRewardedAds implements RewardedAds {
  // 개발 빌드와 iOS(아직 AdMob 앱 없음)는 Google 테스트 광고만 써요. 내 광고를 내가 보면 안 돼요.
  static const _androidUnit = 'ca-app-pub-9527513286831660/7075784350';
  static const _testAndroidUnit = 'ca-app-pub-3940256099942544/5224354917';
  static const _testIosUnit = 'ca-app-pub-3940256099942544/1712485313';

  static String get unitId {
    if (defaultTargetPlatform == TargetPlatform.iOS) return _testIosUnit;
    return kReleaseMode ? _androidUnit : _testAndroidUnit;
  }

  Future<InitializationStatus>? _init;

  @override
  Future<bool> show({required String customData}) async {
    await (_init ??= MobileAds.instance.initialize());
    final loaded = Completer<RewardedAd?>();
    await RewardedAd.load(
      adUnitId: unitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: loaded.complete,
        onAdFailedToLoad: (_) => loaded.complete(null),
      ),
    );
    final ad = await loaded.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () => null,
    );
    if (ad == null) throw const AdUnavailable();
    await ad.setServerSideOptions(
      ServerSideVerificationOptions(customData: customData),
    );
    var earned = false;
    final done = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (!done.isCompleted) done.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        if (!done.isCompleted) done.complete(false);
      },
    );
    await ad.show(onUserEarnedReward: (_, _) => earned = true);
    return done.future;
  }
}

final rewardedAdsProvider = Provider<RewardedAds>((ref) => AdMobRewardedAds());
