import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/repository.dart';
import '../../core/auth/session.dart';
import '../../core/models/models.dart';
import '../../core/ui/widgets.dart';

final entitlementsProvider = FutureProvider.autoDispose<Entitlements>(
  (ref) => ref.read(repositoryProvider).entitlements(),
);

/// 11. 설정: 목표 수정, 구독 관리, 구매 복원, 개인정보처리방침, 로그아웃, 회원 탈퇴
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ent = ref.watch(entitlementsProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.track_changes),
            title: const Text('목표 수정'),
            subtitle: const Text('열량·탄단지, 끼니 수, 알레르기, 싫어하는 재료'),
            onTap: () => context.push('/goal?edit=1'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.workspace_premium),
            title: const Text('구독'),
            subtitle: Text(
              ent == null
                  ? '확인 중'
                  : ent.premium
                  ? '프리미엄 이용 중'
                        '${ent.expiresAt != null ? ' (${mdKo(ent.expiresAt!.toLocal())}까지)' : ''}'
                  : '무료 (일주일 식단 주 1회, 바꾸기 하루 3번)',
            ),
            onTap: () => context.push('/paywall'),
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('구매 복원'),
            onTap: () async {
              try {
                final e = await ref
                    .read(repositoryProvider)
                    .entitlements(refresh: true);
                ref.invalidate(entitlementsProvider);
                if (context.mounted) {
                  showSnack(context, e.premium ? '구독을 복원했어요.' : '복원할 구독이 없어요.');
                }
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('이용약관'),
            onTap: () => _todo(context),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('개인정보처리방침'),
            onTap: () => _todo(context),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('로그아웃'),
            onTap: () => ref.read(sessionProvider.notifier).logout(),
          ),
          ListTile(
            leading: Icon(
              Icons.person_remove_outlined,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(
              '회원 탈퇴',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            onTap: () => _confirmDelete(context, ref),
          ),
          const SizedBox(height: 24),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '식단은 참고용이며 의학적 조언이 아닙니다.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  void _todo(BuildContext context) =>
      showSnack(context, '문서는 출시 준비(M6) 때 연결해요.');

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('회원 탈퇴'),
        content: const Text(
          '목표, 식단, 장보기 기록이 모두 지워지고 되돌릴 수 없어요. '
          '구독은 스토어에서 따로 해지해야 해요.',
        ),
        actions: [
          TextButton(onPressed: () => ctx.pop(false), child: const Text('취소')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              minimumSize: const Size(80, 40),
            ),
            onPressed: () => ctx.pop(true),
            child: const Text('탈퇴'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(sessionProvider.notifier).logout(deleteAccount: true);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}
