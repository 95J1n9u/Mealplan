import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../storage/local_store.dart';

const _releaseAndroidUnit = String.fromEnvironment(
  'ADMOB_INTERSTITIAL_ANDROID',
);
const _testAndroidUnit = 'ca-app-pub-3940256099942544/1033173712';
const _testIosUnit = 'ca-app-pub-3940256099942544/4411468910';

/// 하루에 손으로 바꾸기를 몇 번 하면 전면 광고를 보여 줄지 (2번째부터)
const swapAdFrom = 2;

/// 손으로 메뉴를 바꿀 때의 전면 광고. 자동으로 다시 짤 때는 안 보여요. 구독하면 없어요.
abstract class SwapAds {
  /// 오늘 바꾼 횟수를 세고, 2번째부터 전면 광고를 보여 줘요 (못 불러오면 그냥 넘어가요).
  Future<void> afterSwap({required bool premium});
}

class AdMobSwapAds implements SwapAds {
  AdMobSwapAds(this._store);

  final LocalStore _store;
  static const _key = 'swap_count';

  String? get _unit {
    if (kIsWeb) return null;
    if (!kReleaseMode) return Platform.isIOS ? _testIosUnit : _testAndroidUnit;
    if (Platform.isIOS || _releaseAndroidUnit.isEmpty) return null;
    return _releaseAndroidUnit;
  }

  @override
  Future<void> afterSwap({required bool premium}) async {
    final now = DateTime.now();
    final today = '${now.year}-${now.month}-${now.day}';
    final saved = _store.getJson(_key);
    final count = (saved?['day'] == today ? saved!['n'] as int : 0) + 1;
    await _store.setJson(_key, {'day': today, 'n': count});
    final unit = _unit;
    if (premium || count < swapAdFrom || unit == null) return;
    final loaded = Completer<InterstitialAd?>();
    await InterstitialAd.load(
      adUnitId: unit,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: loaded.complete,
        onAdFailedToLoad: (_) => loaded.complete(null),
      ),
    );
    final ad = await loaded.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => null,
    );
    if (ad == null) return;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) => ad.dispose(),
      onAdFailedToShowFullScreenContent: (ad, _) => ad.dispose(),
    );
    await ad.show();
  }
}

class NoSwapAds implements SwapAds {
  @override
  Future<void> afterSwap({required bool premium}) async {}
}

final swapAdsProvider = Provider<SwapAds>(
  (ref) => AdMobSwapAds(ref.watch(localStoreProvider)),
);
