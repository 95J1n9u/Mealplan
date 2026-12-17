import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/auth/kakao.dart';
import '../../core/auth/session.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/widgets.dart';

/// 2. 로그인. 카카오는 연결돼 있고, Apple은 iPhone 앱을 만들 때 붙여요(Android에서는 숨겨요).
/// 개발 빌드에서는 개발용 로그인으로도 들어갈 수 있어요.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _busy = false;

  Future<void> _devLogin() async {
    setState(() => _busy = true);
    try {
      final isNew = await ref.read(repositoryProvider).loginDev();
      await ref.read(sessionProvider.notifier).loggedIn(isNew: isNew);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _kakaoLogin() async {
    setState(() => _busy = true);
    try {
      final token = await kakaoAccessToken();
      final isNew = await ref.read(repositoryProvider).loginKakao(token);
      await ref.read(sessionProvider.notifier).loggedIn(isNew: isNew);
    } on KakaoLoginCancelled {
      // 사용자가 닫았으면 아무것도 안 해요.
    } on StateError catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notReady(String name) {
    showSnack(context, '$name 로그인은 앱 키를 등록한 뒤 연결돼요.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(flex: 2),
              const Center(child: Mascot(mood: MascotMood.cheer, size: 140)),
              const SizedBox(height: 24),
              Text(
                '잇츠플랜',
                textAlign: TextAlign.center,
                style: TossTextStyle.t2(
                  color: AppColors.title,
                  weight: TossFontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '운동하는 사람을 위한 탄단지 식단',
                textAlign: TextAlign.center,
                style: TossTextStyle.t6(color: AppColors.sub),
              ),
              const Spacer(flex: 3),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFEE500),
                  foregroundColor: const Color(0xD9000000),
                ),
                onPressed: _busy ? null : _kakaoLogin,
                icon: const Icon(Icons.chat_bubble, size: 20),
                label: const Text('카카오로 시작하기'),
              ),
              // Apple 로그인은 iPhone에서만 보여줘요 (Android에는 필요 없어요).
              if (!kIsWeb && Platform.isIOS) ...[
                const SizedBox(height: 8),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _busy ? null : () => _notReady('Apple'),
                  icon: const Icon(Icons.apple, size: 22),
                  label: const Text('Apple로 시작하기'),
                ),
              ],
              if (kDebugMode) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _devLogin,
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.developer_mode, size: 20),
                  label: const Text('개발용 로그인 (로컬 서버)'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
