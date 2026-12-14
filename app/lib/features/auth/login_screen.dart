import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/repository.dart';
import '../../core/auth/session.dart';
import '../../core/ui/widgets.dart';

/// 2. 로그인. 카카오·Apple SDK 연결은 앱 키를 받은 뒤 붙여요 (아침 확인 목록).
/// 개발 빌드에서는 로컬 서버의 개발용 로그인으로 들어갈 수 있어요.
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

  void _notReady(String name) {
    showSnack(context, '$name 로그인은 앱 키를 등록한 뒤 연결돼요.');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(Icons.restaurant_menu, size: 56, color: scheme.primary),
              const SizedBox(height: 16),
              Text(
                '식단표',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text('운동하는 사람을 위한 탄단지 식단', textAlign: TextAlign.center),
              const Spacer(),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFEE500),
                  foregroundColor: Colors.black87,
                ),
                onPressed: _busy ? null : () => _notReady('카카오'),
                icon: const Icon(Icons.chat_bubble),
                label: const Text('카카오로 시작하기'),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                ),
                onPressed: _busy ? null : () => _notReady('Apple'),
                icon: const Icon(Icons.apple),
                label: const Text('Apple로 시작하기'),
              ),
              if (kDebugMode) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _devLogin,
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.developer_mode),
                  label: const Text('개발용 로그인 (로컬 서버)'),
                ),
              ],
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
