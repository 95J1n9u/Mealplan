import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/settings/settings_screen.dart' show entitlementsProvider;

/// 출시용 배너 광고 단위 ID는 빌드할 때 넣어요 (공개값). 없으면 출시 빌드에선 배너를 안 보여요.
const _releaseAndroidUnit = String.fromEnvironment('ADMOB_BANNER_ANDROID');
const _releaseIosUnit = String.fromEnvironment('ADMOB_BANNER_IOS');
const _testAndroidUnit = 'ca-app-pub-3940256099942544/6300978111';
const _testIosUnit = 'ca-app-pub-3940256099942544/2934735716';

String? _unitId() {
  if (kIsWeb) return null;
  if (!kReleaseMode) return Platform.isIOS ? _testIosUnit : _testAndroidUnit;
  final id = Platform.isIOS ? _releaseIosUnit : _releaseAndroidUnit;
  return id.isEmpty ? null : id;
}

/// 배너를 보여도 되는지 (테스트에서는 끄고 써요)
final bannerAdsProvider = Provider<bool>((ref) => true);

/// 탭 화면 아래 배너 (구독하면 없어요). 기록·사진·가입 화면과 영상 재생 화면은 탭 밖이라 안 보여요.
class BottomBanner extends ConsumerStatefulWidget {
  const BottomBanner({super.key});

  @override
  ConsumerState<BottomBanner> createState() => _BottomBannerState();
}

class _BottomBannerState extends ConsumerState<BottomBanner> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _started = false;

  Future<void> _load(double width) async {
    _started = true;
    final unit = _unitId();
    if (unit == null) return;
    // 새 함수(getLargeAnchored…)는 배너가 더 커져서 화면을 가려요. 지금 크기를 지키려고 그대로 써요.
    // ignore: deprecated_member_use
    final size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(
      width.truncate(),
    );
    if (size == null || !mounted) return;
    final ad = BannerAd(
      adUnitId: unit,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    );
    _ad = ad;
    await ad.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(bannerAdsProvider)) return const SizedBox.shrink();
    final ent = ref.watch(entitlementsProvider).value;
    // 구독 여부를 모르면 아직 안 보여요 (구독자에게 광고가 깜빡 보이지 않게).
    if (ent == null || ent.premium) return const SizedBox.shrink();
    if (!_started) {
      final width = MediaQuery.sizeOf(context).width;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(width));
    }
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return SizedBox(
      width: ad.size.width.toDouble(),
      height: ad.size.height.toDouble(),
      child: AdWidget(ad: ad),
    );
  }
}
