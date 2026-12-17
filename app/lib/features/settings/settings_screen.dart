import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/auth/session.dart';
import '../../core/billing/billing.dart';
import '../../core/legal.dart';
import '../../core/models/models.dart';
import '../../core/storage/local_store.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/reminder_prompt.dart';
import '../subscription/purchase_flow.dart';

final entitlementsProvider = FutureProvider.autoDispose<Entitlements>(
  (ref) => ref.read(repositoryProvider).entitlements(),
);

final _remindersOnProvider = Provider.autoDispose<bool>(
  (ref) => ref.read(localStoreProvider).getBool(Keys.mealReminders),
);

final _consentsProvider = FutureProvider.autoDispose<Set<String>>(
  (ref) => ref.read(repositoryProvider).getConsents(),
);

/// 11. 설정: 목표 수정, 구독 관리, 구매 복원, 개인정보처리방침, 로그아웃, 회원 탈퇴
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ent = ref.watch(entitlementsProvider).value;
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(backgroundColor: AppColors.page, title: const Text('설정')),
      body: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 24),
        children: [
          _group([
            _row(
              icon: Icons.track_changes,
              title: '목표 수정',
              subtitle: '열량·탄단지, 끼니 수, 알레르기, 싫어하는 재료',
              onTap: () => context.push('/goal?edit=1'),
            ),
            _row(
              icon: Icons.restaurant_menu,
              title: '입맛 다시 고르기',
              subtitle: '좋아하는 메뉴를 고르면 더 자주 넣어 드려요',
              onTap: () => context.push('/taste'),
            ),
            _aiConsentRow(context, ref),
            _reminderRow(context, ref),
          ]),
          _group([
            _row(
              icon: Icons.workspace_premium,
              title: '구독',
              subtitle: ent == null
                  ? '확인 중'
                  : ent.premium
                  ? '프리미엄 이용 중'
                        '${ent.expiresAt != null ? ' (${mdKo(ent.expiresAt!.toLocal())}까지)' : ''}'
                  : '무료 (3일 식단 하루 2번, 바꾸기 하루 3번)',
              onTap: () => context.push('/paywall'),
            ),
            _row(
              icon: Icons.restore,
              title: '구매 복원',
              onTap: () async {
                try {
                  final e = await restorePurchases(ref);
                  if (context.mounted) {
                    showSnack(
                      context,
                      e.premium ? '구독을 복원했어요.' : '복원할 구독이 없어요.',
                    );
                  }
                } on BillingException catch (e) {
                  if (context.mounted && !e.cancelled) {
                    showSnack(context, e.message);
                  }
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
          ]),
          _group([
            _row(
              icon: Icons.description_outlined,
              title: '이용약관',
              onTap: () => openLegal(context, LegalDoc.terms),
            ),
            _row(
              icon: Icons.privacy_tip_outlined,
              title: '개인정보처리방침',
              onTap: () => openLegal(context, LegalDoc.privacy),
            ),
            _row(
              icon: Icons.favorite_border,
              title: '만든 곳',
              subtitle: '이모지·글꼴·오픈소스 출처',
              onTap: () => _credits(context),
            ),
          ]),
          _group([
            _row(
              icon: Icons.logout,
              title: '로그아웃',
              onTap: () => ref.read(sessionProvider.notifier).logout(),
            ),
            _row(
              icon: Icons.person_remove_outlined,
              title: '회원 탈퇴',
              danger: true,
              onTap: () => _confirmDelete(context, ref),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              '식단은 참고용이고 의학적 조언이 아니에요.\n'
              'Tossface ⓒ Viva Republica',
              style: TossTextStyle.st12(color: AppColors.hint),
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(List<Widget> rows) => SectionCard(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(children: rows),
  );

  Widget _row({
    required IconData icon,
    required String title,
    String? subtitle,
    bool danger = false,
    required VoidCallback onTap,
  }) => ListTile(
    leading: Icon(icon, color: danger ? AppColors.danger : TossColors.grey500),
    title: Text(
      title,
      style: danger ? const TextStyle(color: AppColors.danger) : null,
    ),
    subtitle: subtitle == null ? null : Text(subtitle),
    trailing: const Icon(Icons.chevron_right, color: TossColors.grey300),
    onTap: onTap,
  );

  /// 출처 표기: 토스페이스 이모지(이용 조건상 표기 필요)와 글꼴·오픈소스
  void _credits(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '만든 곳',
              style: TossTextStyle.t4(
                color: AppColors.title,
                weight: TossFontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '이모지',
              style: TossTextStyle.st11(
                color: AppColors.hint,
                weight: TossFontWeight.semiBold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Tossface ⓒ Viva Republica\nhttps://toss.im/tossface/copyright',
              style: TossTextStyle.t6(color: AppColors.body),
            ),
            const SizedBox(height: 16),
            Text(
              '글꼴',
              style: TossTextStyle.st11(
                color: AppColors.hint,
                weight: TossFontWeight.semiBold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Pretendard (SIL Open Font License 1.1)\nⓒ Kil Hyung-jin',
              style: TossTextStyle.t6(color: AppColors.body),
            ),
            const SizedBox(height: 16),
            Text(
              '오픈소스',
              style: TossTextStyle.st11(
                color: AppColors.hint,
                weight: TossFontWeight.semiBold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'toss_design_system (MIT) 외 Flutter 패키지',
              style: TossTextStyle.t6(color: AppColors.body),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () =>
                  showLicensePage(context: ctx, applicationName: '잇츠플랜'),
              child: const Text('라이선스 전체 보기'),
            ),
          ],
        ),
      ),
    );
  }

  /// 끼니 기록 알림 (아침·점심·저녁 뒤)
  Widget _reminderRow(BuildContext context, WidgetRef ref) {
    final on = ref.watch(_remindersOnProvider);
    return _row(
      icon: Icons.notifications_none,
      title: '끼니 기록 알림',
      subtitle: on ? '켜짐 · 아침 9:30, 점심 13:30, 저녁 20:00' : '꺼짐',
      onTap: () async {
        await setMealReminders(context, ref, !on);
        ref.invalidate(_remindersOnProvider);
      },
    );
  }

  /// 선택 동의: AI 식단 추천을 위한 정보 전송 (Anthropic). 끄면 규칙 식단으로 만들어요.
  Widget _aiConsentRow(BuildContext context, WidgetRef ref) {
    final on = ref.watch(_consentsProvider).value?.contains('ai_transfer');
    return _row(
      icon: Icons.auto_awesome_outlined,
      title: 'AI 식단 추천 정보 전송',
      subtitle: on == null
          ? '확인 중'
          : on
          ? '켜짐 · 목표 숫자와 선호만 이름 없이 보내요'
          : '꺼짐 · 규칙으로 식단을 만들어요',
      onTap: on == null
          ? () {}
          : () async {
              try {
                await ref
                    .read(repositoryProvider)
                    .setConsent('ai_transfer', !on);
                ref.invalidate(_consentsProvider);
                if (context.mounted) {
                  showSnack(context, on ? 'AI 정보 전송을 껐어요.' : 'AI 정보 전송을 켰어요.');
                }
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('정말 탈퇴할까요?'),
        content: const Text(
          '목표, 식단, 장보기 기록이 모두 지워지고 되돌릴 수 없어요. '
          '구독은 스토어에서 따로 해지해야 해요.',
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: dialogActions(
          context: ctx,
          cancel: '취소',
          confirm: '탈퇴하기',
          danger: true,
          onConfirm: () => ctx.pop(true),
        ),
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
