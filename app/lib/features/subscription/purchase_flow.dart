import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/repository.dart';
import '../../core/billing/billing.dart';
import '../../core/models/models.dart';
import '../settings/settings_screen.dart' show entitlementsProvider;

/// 스토어 결제가 끝난 뒤 서버에 구독 상태를 다시 읽어 달라고 해요 (RevenueCat → 서버).
Future<Entitlements> syncEntitlements(WidgetRef ref) async {
  final ent = await ref.read(repositoryProvider).entitlements(refresh: true);
  ref.invalidate(entitlementsProvider);
  return ent;
}

/// 구매 복원: 스토어의 예전 구매를 이 계정으로 가져온 뒤 서버 상태를 다시 읽어요.
Future<Entitlements> restorePurchases(WidgetRef ref) async {
  final billing = ref.read(billingProvider);
  if (billing.available) {
    final ent = await ref.read(repositoryProvider).entitlements();
    if (ent.appUserId != null) await billing.restore(ent.appUserId!);
  }
  return syncEntitlements(ref);
}
