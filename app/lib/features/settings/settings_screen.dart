import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/auth/session.dart';
import '../../core/billing/billing.dart';
import '../../core/legal.dart';
import '../../core/models/models.dart';
import '../../core/notify/meal_times.dart';
import '../../core/storage/local_store.dart';
import '../../core/time/clock.dart';
import '../../core/ui/blue_header.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../plan/meal_photos.dart';
import '../plan/plan_state.dart';
import '../plan/reminder_prompt.dart';
import '../plan/today_cards.dart';
import '../plans/saved_plans_screen.dart';
import '../subscription/purchase_flow.dart';
import '../weight/weight_log.dart';
import 'meal_times_sheet.dart';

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
                : HeaderChip(
                    ent.onTrial
                        ? '프리미엄 체험 중'
                        : ent.premium
                        ? '프리미엄 이용 중'
                        : '무료 이용 중',
                  ),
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
          const SizedBox(height: 4),
          _Group(
            title: '내 식단',
            children: [
              _Item(
                icon: Icons.restaurant_menu,
                title: '입맛',
                onTap: () => context.push('/taste'),
              ),
              _Item(
                icon: Icons.kitchen_outlined,
                title: '기본 재료',
                onTap: () => context.push('/pantry'),
              ),
              _Item(
                icon: Icons.history,
                title: '지난 식단',
                onTap: () => context.push('/history'),
              ),
              _Item(
                icon: Icons.monitor_weight_outlined,
                title: '몸무게 기록',
                value: switch (ref.watch(weightLogProvider).value) {
                  final l? when l.isNotEmpty => '${fmtKg(l.last.kg)}kg',
                  _ => null,
                },
                onTap: () => context.push('/weight'),
              ),
              _Item(
                icon: Icons.insights_outlined,
                title: '주간 리포트',
                value: ent?.premium == true ? null : '구독',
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
            ],
          ),
          _Group(
            title: '앱 설정',
            children: [
              _Switch(
                icon: Icons.notifications_none,
                title: '끼니 기록 알림',
                value: remindersOn,
                onChanged: (v) async {
                  await setMealReminders(context, ref, v);
                  ref.invalidate(_remindersOnProvider);
                  if (!v && context.mounted) {
                    showSnack(context, '끼니 기록 알림을 껐어요.');
                  }
                },
              ),
              _Item(
                icon: Icons.schedule,
                title: '식사 시간',
                value: [
                  for (final l in MealTimes.labels)
                    clockText(ref.watch(mealTimesProvider).of(l)!),
                ].join(' · '),
                onTap: () => showMealTimes(context),
              ),
              _Switch(
                icon: Icons.soup_kitchen_outlined,
                title: '쉬운 요리 위주',
                value: ref.watch(_easyOnProvider),
                onChanged: (v) async {
                  await ref
                      .read(localStoreProvider)
                      .setBool(Keys.easyCookingOff, !v);
                  ref.invalidate(_easyOnProvider);
                },
              ),
            ],
          ),
          _Group(
            title: '구독',
            children: [
              _Item(
                icon: Icons.workspace_premium_outlined,
                title: '구독 관리',
                value: switch (ent) {
                  null => null,
                  final e when e.onTrial => '체험 ${e.trialDaysLeft(now)}일 남음',
                  final e when e.premium => '이용 중',
                  final e when e.trialAvailable => '7일 무료 체험',
                  _ => '무료',
                },
                onTap: () => context.push('/paywall'),
              ),
              _Item(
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
            ],
          ),
          _Group(
            title: '정보',
            children: [
              _Item(
                icon: Icons.rate_review_outlined,
                title: '의견 보내기',
                onTap: () => context.push('/feedback'),
              ),
              _Item(
                icon: Icons.description_outlined,
                title: '약관 및 정보',
                onTap: () => _legalSheet(context),
              ),
              if (ent?.contact case final email?)
                _Item(
                  icon: Icons.mail_outline,
                  title: '문의하기',
                  value: '메일',
                  onTap: () => openContact(context, email),
                ),
            ],
          ),
          // 점검용 빌드(debug, profile)에서만 보여요
          if (!kReleaseMode)
            _Group(
              title: '개발자 모드',
              children: [
                if (ent?.kakaoId case final id?)
                  _Item(
                    icon: Icons.badge_outlined,
                    title: '내 카카오 회원번호',
                    value: id,
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: id));
                      if (context.mounted) {
                        showSnack(
                          context,
                          '복사했어요. Render의 TESTER_KAKAO_IDS에 넣으면 프리미엄이 돼요.',
                        );
                      }
                    },
                  ),
                _Item(
                  icon: Icons.restart_alt,
                  title: '처음 상태로 초기화',
                  danger: true,
                  onTap: () => _confirmReset(context, ref),
                ),
              ],
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () => _confirmLogout(context, ref),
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

  /// 개발자 모드: 서버 계정과 이 폰의 기록(식단·사진·알림·설정)을 모두 지우고 처음 화면으로 가요.
  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('로그아웃할까요?'),
        content: const Text(
          '식단과 기록은 계정에 남아 있어서 다시 로그인하면 볼 수 있어요. '
          '이 휴대폰에 모은 사진도 같은 계정으로 로그인하면 다시 보여요. 기록 알림은 꺼져요.',
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: dialogActions(
          context: ctx,
          cancel: '취소',
          confirm: '로그아웃',
          onConfirm: () => ctx.pop(true),
        ),
      ),
    );
    if (ok == true) await ref.read(sessionProvider.notifier).logout();
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('처음 상태로 초기화할까요?'),
        content: const Text(
          '이 계정과 식단·기록, 이 폰에 저장한 사진·알림·설정을 모두 지우고 '
          '처음 설치한 화면으로 돌아가요. 다시 로그인하면 가입부터 해요.',
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: dialogActions(
          context: ctx,
          cancel: '취소',
          confirm: '초기화',
          danger: true,
          onConfirm: () => ctx.pop(true),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(mealDiaryProvider.notifier).clearAll();
    } catch (_) {}
    try {
      await ref.read(sessionProvider.notifier).resetAll();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('정말 탈퇴할까요?'),
        content: const Text(
          '목표, 식단, 장보기 기록과 이 휴대폰에 모은 식단 사진이 모두 지워지고 되돌릴 수 없어요. '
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
    final photos = ref.read(mealDiaryProvider.notifier);
    // 탈퇴하면 토큰이 사라져서, 어느 계정의 사진을 지울지 먼저 알아 둬요.
    String? account;
    try {
      account = await ref.read(repositoryProvider).accountId();
    } catch (_) {}
    if (!context.mounted) return;
    try {
      await ref.read(sessionProvider.notifier).logout(deleteAccount: true);
      try {
        await photos.clearAll(account);
      } catch (_) {}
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

/// 설정 묶음: 작은 회색 제목 + 흰 카드 안의 줄들
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Text(
            title,
            style: TossTextStyle.st12(
              color: AppColors.hint,
              weight: TossFontWeight.semiBold,
            ),
          ),
        ),
        SectionCard(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: children),
        ),
      ],
    );
  }
}

/// 누르면 다른 화면으로 가는 줄. 오른쪽에 짧은 상태 글을 붙일 수 있어요.
class _Item extends StatelessWidget {
  const _Item({
    required this.icon,
    required this.title,
    required this.onTap,
    this.value,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? value;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(
              icon,
              size: 22,
              color: danger ? TossColors.red500 : TossColors.grey500,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TossTextStyle.t6(
                  color: danger ? TossColors.red500 : AppColors.title,
                  weight: TossFontWeight.medium,
                ),
              ),
            ),
            if (value != null) ...[
              Text(value!, style: TossTextStyle.st11(color: AppColors.hint)),
              const SizedBox(width: 4),
            ],
            const Icon(Icons.chevron_right, color: TossColors.grey300),
          ],
        ),
      ),
    );
  }
}

/// 켜고 끄는 줄
class _Switch extends StatelessWidget {
  const _Switch({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Row(
        children: [
          Icon(icon, size: 22, color: TossColors.grey500),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TossTextStyle.t6(
                color: AppColors.title,
                weight: TossFontWeight.medium,
              ),
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
