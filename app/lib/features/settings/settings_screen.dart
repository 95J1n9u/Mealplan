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
import '../../core/time/clock.dart';
import '../../core/ui/blue_header.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/plan_state.dart';
import '../plan/reminder_prompt.dart';
import '../plan/today_cards.dart';
import '../plans/saved_plans_screen.dart';
import '../subscription/purchase_flow.dart';

final entitlementsProvider = FutureProvider.autoDispose<Entitlements>(
  (ref) => ref.read(repositoryProvider).entitlements(),
);

final _remindersOnProvider = Provider.autoDispose<bool>(
  (ref) => ref.read(localStoreProvider).getBool(Keys.mealReminders),
);

final _easyOnProvider = Provider.autoDispose<bool>(
  (ref) => !ref.read(localStoreProvider).getBool(Keys.easyCookingOff),
);

final _profileProvider = FutureProvider.autoDispose<Profile?>(
  (ref) => ref.read(repositoryProvider).getProfile(),
);

/// 이번 식단 기록 요약: 목표 안에 먹은 날, 단백질 채운 비율
class PlanStats {
  const PlanStats({required this.inTargetDays, required this.proteinPct});

  /// 다 기록한 날 중 먹은 열량이 목표 ±10% 안인 날
  final int inTargetDays;

  /// 기록한 끼니 단백질 합 ÷ 그 날들 목표 단백질 합 (기록이 없으면 null)
  final int? proteinPct;

  factory PlanStats.of(Plan? plan, DateTime now) {
    if (plan == null) return const PlanStats(inTargetDays: 0, proteinPct: null);
    var inTarget = 0;
    var had = 0.0;
    var goal = 0.0;
    for (final d in plan.days) {
      if (d.date.isAfter(now)) continue;
      final eaten = eatenTotals(d);
      if (eaten == null) continue;
      had += eaten.proteinG;
      goal += d.targets.proteinG;
      if (dayRecorded(d) &&
          (eaten.kcal - d.targets.kcal).abs() <= d.targets.kcal * 0.1) {
        inTarget++;
      }
    }
    return PlanStats(
      inTargetDays: inTarget,
      proteinPct: goal <= 0 ? null : (had / goal * 100).clamp(0, 100).round(),
    );
  }
}

/// 11. 설정: 파란 머리(함께한 날, 기록 요약, 목표) + 바로가기 + 쉬운 요리·구매 복원·약관 및 정보
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ent = ref.watch(entitlementsProvider).value;
    final now = ref.watch(clockProvider)();
    final plan = ref.watch(currentPlanProvider).value?.plan;
    final streak = ref.watch(streakProvider);
    final stats = PlanStats.of(plan, now);
    final profile = ref.watch(_profileProvider).value;
    final plans = ref.watch(plansListProvider).value ?? const [];
    DateTime? since;
    for (final p in plans) {
      final c = p.createdAt.toLocal();
      if (since == null || c.isBefore(since)) since = c;
    }
    final together = since == null
        ? null
        : DateTime(now.year, now.month, now.day)
                  .difference(DateTime(since.year, since.month, since.day))
                  .inDays +
              1;
    final remindersOn = ref.watch(_remindersOnProvider);
    return Scaffold(
      backgroundColor: AppColors.page,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          BlueHeader(
            title: '설정',
            bottomRadius: 24,
            chip: ent == null
                ? null
                : HeaderChip(ent.premium ? '프리미엄 이용 중' : '무료 이용 중'),
            children: [
              const SizedBox(height: 8),
              Row(
                children: [
                  const Mascot(mood: MascotMood.cheer, size: 56),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      together == null
                          ? '잇츠플랜에 오신 걸 환영해요'
                          : '잇츠플랜과 함께한 지 $together일째',
                      style: TossTextStyle.t5(
                        color: Colors.white,
                        weight: TossFontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              HeaderTiles(
                tiles: [
                  HeaderTile(label: '연속 기록', value: '$streak일'),
                  HeaderTile(
                    label: '이번 식단 목표 안',
                    value: '${stats.inTargetDays}일',
                  ),
                  HeaderTile(
                    label: '단백질 채움',
                    value: stats.proteinPct == null
                        ? '-'
                        : '${stats.proteinPct}%',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _GoalRow(profile: profile),
            ],
          ),
          const SizedBox(height: 12),
          SectionCard(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Row(
              children: [
                _Shortcut(
                  icon: Icons.restaurant_menu,
                  label: '입맛',
                  onTap: () => context.push('/taste'),
                ),
                _Shortcut(
                  icon: Icons.history,
                  label: '지난 식단',
                  onTap: () => context.push('/history'),
                ),
                _Shortcut(
                  icon: Icons.insights_outlined,
                  label: '주간 리포트',
                  onTap: () {
                    final premium =
                        ref.read(entitlementsProvider).value?.premium ?? false;
                    if (premium) {
                      context.push('/report');
                    } else {
                      askUpgrade(
                        context,
                        '주간 리포트와 코치 한마디는 구독에서 볼 수 있어요',
                        action: '구독 알아보기',
                      );
                    }
                  },
                ),
                _Shortcut(
                  icon: Icons.kitchen_outlined,
                  label: '기본 재료',
                  onTap: () => context.push('/pantry'),
                ),
                _Shortcut(
                  icon: remindersOn
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_none,
                  label: '알림',
                  status: remindersOn ? '켜짐' : '꺼짐',
                  onTap: () async {
                    await setMealReminders(context, ref, !remindersOn);
                    ref.invalidate(_remindersOnProvider);
                    if (remindersOn && context.mounted) {
                      showSnack(context, '끼니 기록 알림을 껐어요.');
                    }
                  },
                ),
                _Shortcut(
                  icon: Icons.workspace_premium_outlined,
                  label: '구독',
                  status: ent?.premium == true ? '프리미엄' : null,
                  onTap: () => context.push('/paywall'),
                ),
              ],
            ),
          ),
          SectionCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                SwitchListTile(
                  value: ref.watch(_easyOnProvider),
                  onChanged: (v) async {
                    await ref
                        .read(localStoreProvider)
                        .setBool(Keys.easyCookingOff, !v);
                    ref.invalidate(_easyOnProvider);
                  },
                  secondary: const Icon(
                    Icons.soup_kitchen_outlined,
                    color: TossColors.grey500,
                  ),
                  title: const Text('쉬운 요리 위주'),
                  subtitle: const Text('새 식단에서 손이 많이 가는 메뉴는 빼요'),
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
                _row(
                  icon: Icons.description_outlined,
                  title: '약관 및 정보',
                  subtitle: '이용약관 · 개인정보처리방침 · 오픈소스 출처',
                  onTap: () => _legalSheet(context),
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () => ref.read(sessionProvider.notifier).logout(),
                child: Text(
                  '로그아웃',
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ),
              Text('·', style: TossTextStyle.st11(color: AppColors.hint)),
              TextButton(
                onPressed: () => _confirmDelete(context, ref),
                child: Text(
                  '회원 탈퇴',
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              '식단은 참고용이고 의학적 조언이 아니에요.',
              textAlign: TextAlign.center,
              style: TossTextStyle.st12(color: AppColors.hint),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) => ListTile(
    leading: Icon(icon, color: TossColors.grey500),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle),
    trailing: const Icon(Icons.chevron_right, color: TossColors.grey300),
    onTap: onTap,
  );

  /// 약관 및 정보: 이용약관, 개인정보처리방침, 출처 표기(토스페이스 이용 조건)·라이선스
  void _legalSheet(BuildContext context) {
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Text(
        t,
        style: TossTextStyle.st11(
          color: AppColors.hint,
          weight: TossFontWeight.semiBold,
        ),
      ),
    );
    Widget link(String t, VoidCallback onTap) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(t),
      trailing: const Icon(Icons.chevron_right, color: TossColors.grey300),
      onTap: onTap,
    );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '약관 및 정보',
                style: TossTextStyle.t4(
                  color: AppColors.title,
                  weight: TossFontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              link('이용약관', () => openLegal(context, LegalDoc.terms)),
              link('개인정보처리방침', () => openLegal(context, LegalDoc.privacy)),
              label('글꼴'),
              Text(
                'Pretendard (SIL Open Font License 1.1)\nⓒ Kil Hyung-jin',
                style: TossTextStyle.t6(color: AppColors.body),
              ),
              label('오픈소스'),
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
      ),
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

/// 목표 한 줄과 수정 버튼 (진한 파랑 칸)
class _GoalRow extends StatelessWidget {
  const _GoalRow({required this.profile});

  final Profile? profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      decoration: BoxDecoration(
        color: headerDeep,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              p == null
                  ? '내 목표'
                  : '목표 ${_comma(p.kcal)}kcal · 단백질 ${fmt(p.proteinG)}g · '
                        '하루 ${p.mealsPerDay}끼',
              style: TossTextStyle.st11(
                color: Colors.white,
                weight: TossFontWeight.semiBold,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => context.push('/goal?edit=1'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                child: Text(
                  '목표 수정',
                  style: TossTextStyle.st12(
                    color: headerDeep,
                    weight: TossFontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _comma(int n) {
  final s = n.toString();
  if (s.length <= 3) return s;
  return '${s.substring(0, s.length - 3)},${s.substring(s.length - 3)}';
}

/// 바로가기 아이콘 한 칸
class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.label,
    required this.onTap,
    this.status,
  });

  final IconData icon;
  final String label;
  final String? status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.primaryWeak,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: AppColors.primary),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TossTextStyle.st11(
                  color: AppColors.body,
                  weight: TossFontWeight.semiBold,
                ),
              ),
              SizedBox(
                height: 16,
                child: status == null
                    ? null
                    : Text(
                        status!,
                        style: TossTextStyle.st12(color: AppColors.hint),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
