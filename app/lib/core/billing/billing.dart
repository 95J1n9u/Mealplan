import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// 스토어에서 받은 구독 상품 하나.
class SubscriptionOffer {
  const SubscriptionOffer({
    required this.yearly,
    required this.price,
    this.perMonth,
    this.raw,
  });

  final bool yearly;

  /// 스토어가 알려 준 가격 문구 (예: ₩49,000)
  final String price;

  /// 스토어가 계산해 준 한 달 가격 문구 (예: ₩4,083). 못 받으면 null
  final String? perMonth;
  final Object? raw;
}

/// 결제를 못 했어요. [cancelled]면 사용자가 닫은 거라 알림을 띄우지 않아요.
class BillingException implements Exception {
  const BillingException(this.message, {this.cancelled = false});

  final String message;
  final bool cancelled;

  @override
  String toString() => message;
}

/// 구독 결제(RevenueCat). 유료 확인은 항상 서버(/me/entitlements)가 해요.
/// 여기서는 스토어 결제만 하고, 끝나면 서버에 다시 읽어 달라고 해요.
abstract class Billing {
  /// 결제를 쓸 수 있는지 (키가 없으면 개발 빌드라 못 써요).
  bool get available;

  /// 월간·연간 상품. 스토어에서 못 받으면 빈 목록이에요.
  Future<List<SubscriptionOffer>> offers(String appUserId);

  Future<void> buy(String appUserId, SubscriptionOffer offer);

  /// 앱을 지웠다 깔았거나 폰을 바꿨을 때 예전 구매를 이 계정으로 다시 가져와요.
  Future<void> restore(String appUserId);

  Future<void> logOut();
}

class RevenueCatBilling implements Billing {
  // RevenueCat 공개 SDK 키(goog_...). 비밀키가 아니지만 저장소에 두지 않고 빌드할 때 넣어요.
  static const _googleKey = String.fromEnvironment('REVENUECAT_GOOGLE_KEY');
  static const _appleKey = String.fromEnvironment('REVENUECAT_APPLE_KEY');

  String get _key =>
      defaultTargetPlatform == TargetPlatform.iOS ? _appleKey : _googleKey;

  bool _configured = false;

  @override
  bool get available => _key.isNotEmpty;

  Future<void> _login(String appUserId) async {
    if (!available) {
      throw const BillingException('이 빌드에서는 결제를 쓸 수 없어요');
    }
    if (!_configured) {
      await Purchases.configure(
        PurchasesConfiguration(_key)..appUserID = appUserId,
      );
      _configured = true;
    } else if (await Purchases.appUserID != appUserId) {
      await Purchases.logIn(appUserId);
    }
  }

  Future<T> _guard<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      throw switch (code) {
        PurchasesErrorCode.purchaseCancelledError => const BillingException(
          '결제를 취소했어요',
          cancelled: true,
        ),
        PurchasesErrorCode.networkError => const BillingException(
          '인터넷 연결을 확인해 주세요',
        ),
        PurchasesErrorCode.paymentPendingError => const BillingException(
          '결제가 승인되면 프리미엄이 열려요',
        ),
        PurchasesErrorCode.productAlreadyPurchasedError =>
          const BillingException('이미 구독 중이에요. 구매 복원을 눌러 주세요'),
        _ => const BillingException('결제하지 못했어요. 잠시 뒤 다시 해 주세요'),
      };
    }
  }

  @override
  Future<List<SubscriptionOffer>> offers(String appUserId) => _guard(() async {
    await _login(appUserId);
    final current = (await Purchases.getOfferings()).current;
    return [
      if (current?.annual case final p?)
        SubscriptionOffer(
          yearly: true,
          price: p.storeProduct.priceString,
          perMonth: p.storeProduct.pricePerMonthString,
          raw: p,
        ),
      if (current?.monthly case final p?)
        SubscriptionOffer(
          yearly: false,
          price: p.storeProduct.priceString,
          raw: p,
        ),
    ];
  });

  @override
  Future<void> buy(String appUserId, SubscriptionOffer offer) =>
      _guard(() async {
        await _login(appUserId);
        await Purchases.purchase(PurchaseParams.package(offer.raw! as Package));
      });

  @override
  Future<void> restore(String appUserId) => _guard(() async {
    await _login(appUserId);
    await Purchases.restorePurchases();
  });

  @override
  Future<void> logOut() async {
    if (!_configured) return;
    try {
      if (!await Purchases.isAnonymous) await Purchases.logOut();
    } on PlatformException {
      // 이미 로그아웃이면 괜찮아요
    }
  }
}

final billingProvider = Provider<Billing>((ref) => RevenueCatBilling());
