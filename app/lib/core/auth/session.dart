import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/repository.dart';
import '../storage/local_store.dart';

/// 앱이 어느 단계에 있는지: 라우터가 이 값으로 화면을 정해요.
enum SessionPhase {
  loading,
  intro,
  loggedOut,
  needsConsent,
  needsProfile,
  ready,
}

const _consentDone = 'consent_done';

class SessionController extends Notifier<SessionPhase> {
  @override
  SessionPhase build() {
    final repo = ref.read(repositoryProvider);
    repo.onSessionExpired = () => state = SessionPhase.loggedOut;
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
      final profile = await _repo.getProfile();
      state = profile == null ? SessionPhase.needsProfile : SessionPhase.ready;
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

  void profileSaved() => state = SessionPhase.ready;

  Future<void> logout({bool deleteAccount = false}) async {
    if (deleteAccount) {
      await _repo.deleteAccount();
    } else {
      await _repo.logout();
    }
    await _store.clearUserData();
    state = SessionPhase.loggedOut;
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
