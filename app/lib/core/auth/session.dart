import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/repository.dart';
import '../billing/billing.dart';
import '../notify/meal_reminders.dart';
import '../storage/local_store.dart';

/// 앱이 어느 단계에 있는지: 라우터가 이 값으로 화면을 정해요.
enum SessionPhase {
  loading,
  intro,
  loggedOut,
  needsConsent,
  needsProfile,
  needsTaste,
  ready,
}

const _consentDone = 'consent_done';

class SessionController extends Notifier<SessionPhase> {
  @override
  SessionPhase build() {
    final repo = ref.read(repositoryProvider);
    repo.onSessionExpired = () {
      // 처음 켰을 때 로그인 없이 보낸 요청이 401로 끝나도 소개 화면을 건너뛰지 않아요.
      // 아직 단계를 정하는 중이면 refresh가 정해요.
      if (state == SessionPhase.loading || state == SessionPhase.intro) return;
      state = SessionPhase.loggedOut;
    };
    Future.microtask(refresh);
    return SessionPhase.loading;
  }

  LocalStore get _store => ref.read(localStoreProvider);
  Repository get _repo => ref.read(repositoryProvider);

  /// 저장된 토큰과 서버 상태로 지금 단계를 다시 정해요.
  Future<void> refresh() async {
    if (!_store.getBool(Keys.introSeen)) {
      state = SessionPhase.intro;
      return;
    }
    if (!await _repo.hasToken()) {
      state = SessionPhase.loggedOut;
      return;
    }
    if (!_store.getBool(_consentDone)) {
      state = SessionPhase.needsConsent;
      return;
    }
    try {
      // 목표 방향을 아직 안 정했으면(가입 직후, 예전 계정) 목표 입력부터 해요.
      final profile = await _repo.getProfile();
      if (profile == null || profile.goalType == null) {
        state = SessionPhase.needsProfile;
        return;
      }
      // 입맛 고르기는 가입 때 묻지 않아요. 첫 식단을 먼저 보여 주고 식단표 카드로 권해요.
      state = SessionPhase.ready;
    } on ApiException catch (e) {
      if (e.status == 401) {
        state = SessionPhase.loggedOut;
      } else {
        // 오프라인 등: 저장된 식단을 볼 수 있게 홈으로 보내요.
        state = SessionPhase.ready;
      }
    }
  }

  Future<void> finishIntro() async {
    await _store.setBool(Keys.introSeen, true);
    await refresh();
  }

  Future<void> loggedIn({required bool isNew}) async {
    if (isNew) await _store.setBool(_consentDone, false);
    await refresh();
  }

  Future<void> consentsDone() async {
    await _store.setBool(_consentDone, true);
    await refresh();
  }

  /// 프로필 저장이 동의 없음(403)으로 막혔을 때
  void needConsentAgain() {
    _store.setBool(_consentDone, false);
    state = SessionPhase.needsConsent;
  }

  /// 목표를 처음 저장한 뒤: 바로 식단을 만들러 가요 (입맛 고르기는 나중에 권해요).
  Future<void> profileSaved() async {
    state = SessionPhase.ready;
  }

  /// 입맛 고르기를 마쳤거나 건너뛰었어요.
  Future<void> tasteDone({bool skipped = false}) async {
    if (skipped) await _store.setBool(Keys.tasteSkipped, true);
    state = SessionPhase.ready;
  }

  /// 탈퇴하면 토큰이 사라져서, 어느 계정의 몸무게 기록을 지울지 먼저 알아 둬요.
  Future<String> _accountId() async {
    try {
      return await _repo.accountId() ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> logout({bool deleteAccount = false}) async {
    if (deleteAccount) {
      final account = await _accountId();
      await _repo.deleteAccount();
      await _store.setString(Keys.weightLog(account), null);
    } else {
      await _repo.logout();
    }
    await _store.clearUserData();
    // 다음 사람이 이 폰으로 로그인해도 결제가 섞이지 않게 RevenueCat에서도 나가요.
    await ref.read(billingProvider).logOut();
    // 다른 사람이 로그인할 수 있으니 기록 알림도 꺼요.
    try {
      await ref.read(mealRemindersProvider).disable();
    } catch (_) {}
    state = SessionPhase.loggedOut;
  }

  /// 개발자 모드: 서버 계정과 이 폰의 기록을 모두 지우고 처음 설치한 상태로 돌아가요.
  /// 다시 로그인하면 새 계정으로 가입부터 해요.
  Future<void> resetAll() async {
    final account = await _accountId();
    try {
      await _repo.deleteAccount();
    } catch (_) {
      await _repo.logout();
    }
    await _store.clearUserData();
    await _store.setString(Keys.weightLog(account), null);
    await _store.setBool(Keys.introSeen, false);
    try {
      await ref.read(billingProvider).logOut();
    } catch (_) {}
    try {
      await ref.read(mealRemindersProvider).disable();
    } catch (_) {}
    state = SessionPhase.loggedOut;
    state = SessionPhase.intro;
  }
}

final sessionProvider = NotifierProvider<SessionController, SessionPhase>(
  SessionController.new,
);

/// go_router의 refreshListenable에 쓰려고 Riverpod 값을 Listenable로 바꿔요.
class SessionListenable extends ChangeNotifier {
  SessionListenable(Ref ref) {
    ref.listen(sessionProvider, (_, _) => notifyListeners());
  }
}
