import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/billing/billing.dart';
import '../../core/legal.dart';
import '../../core/time/clock.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/emoji.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/widgets.dart';
import '../settings/settings_screen.dart' show entitlementsProvider;
import 'purchase_flow.dart';

// 스토어 가격을 받기 전에 보여 줄 가격
const _yearlyWon = 49000;
const _monthlyWon = 5900;

/// 49000 → 49,000원
String _won(int n) =>
    '${n.toString().replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => ',')}원';

/// 12. 구독 안내와 결제 (RevenueCat → Google Play·App Store).
/// 가격: 월 5,900원, 연 49,000원. 스토어에서 받은 가격이 있으면 그걸 보여 줘요.
class PaywallScreen extends ConsumerStatefulWidget {
  const PaywallScreen({super.key});

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  bool _yearly = true;
  bool _busy = false;
  List<SubscriptionOffer> _offers = const [];
  String? _appUserId;

  @override
  void initState() {
    super.initState();
    _loadOffers();
  }

  Future<void> _loadOffers() async {
    final billing = ref.read(billingProvider);
    if (!billing.available) return;
    try {
      final ent = await ref.read(repositoryProvider).entitlements();
      _appUserId = ent.appUserId;
      if (_appUserId == null) return;
      final offers = await billing.offers(_appUserId!);
      if (mounted) setState(() => _offers = offers);
    } catch (_) {
      // 가격은 기본값으로 보여 주고, 결제를 누를 때 다시 시도해요.
    }
  }

  SubscriptionOffer? _offer(bool yearly) {
    for (final o in _offers) {
      if (o.yearly == yearly) return o;
    }
    return null;
  }

  /// 연간 구독의 한 달 가격. 스토어 가격을 받았으면 스토어 값만 써요 (못 받으면 숨겨요).
  String? _perMonth(SubscriptionOffer? offer) {
    if (offer == null) return '월 ${_won(_yearlyWon ~/ 12 ~/ 10 * 10)}꼴';
    final p = offer.perMonth;
    return p == null ? null : '월 $p꼴';
  }

  Future<void> _buy() async {
    final billing = ref.read(billingProvider);
    if (!billing.available) {
      showSnack(context, '이 빌드에서는 결제를 쓸 수 없어요.');
      return;
    }
    setState(() => _busy = true);
    try {
      if (_offers.isEmpty) await _loadOffers();
      final offer = _offer(_yearly);
      if (offer == null || _appUserId == null) {
        throw const BillingException('상품 정보를 불러오지 못했어요. 잠시 뒤 다시 해 주세요');
      }
      await billing.buy(_appUserId!, offer);
      final ent = await syncEntitlements(ref);
      if (!mounted) return;
      if (ent.premium) {
        showSnack(context, '프리미엄이 열렸어요. 사진 기록과 주간 리포트를 써 보세요.');
        context.pop();
      } else {
        // 웹훅이 늦게 오면 잠깐 무료로 보일 수 있어요.
        showSnack(context, '결제를 확인하고 있어요. 잠시 뒤 설정에서 구매 복원을 눌러 주세요.');
      }
    } on BillingException catch (e) {
      if (mounted && !e.cancelled) showSnack(context, e.message);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 카드 없이 7일 체험. 끝나면 결제 없이 무료로 돌아가요.
  Future<void> _startTrial() async {
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).startTrial();
      ref.invalidate(entitlementsProvider);
      if (!mounted) return;
      showSnack(context, '7일 동안 프리미엄을 모두 써 보세요.');
      context.pop();
    } catch (e) {
      ref.invalidate(entitlementsProvider);
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    try {
      final ent = await restorePurchases(ref);
      if (!mounted) return;
      showSnack(context, ent.premium ? '구독을 복원했어요.' : '복원할 구독이 없어요.');
      if (ent.premium) context.pop();
    } on BillingException catch (e) {
      if (mounted && !e.cancelled) showSnack(context, e.message);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _features = [
    ('🍽', '사진으로 기록', '찍으면 먹은 메뉴를 찾아 줘요. 사진은 내 폰에만 남아요'),
    ('📈', '주간 리포트', '7일 동안 단백질·열량을 얼마나 맞췄는지 한눈에 봐요'),
    ('💡', 'AI 코치 든든이', '오늘 식단과 기록을 보고 궁금한 걸 바로 답해 줘요'),
    ('📊', '코치 한마디', '내 기록을 보고 다음 3일에 무엇을 바꾸면 좋을지 알려 줘요'),
    ('✨', 'AI 식단 · 무제한 바꾸기 · 광고 없음', '무료는 첫 식단만 AI, 바꾸기 하루 3번, 광고가 나와요'),
  ];

  @override
  Widget build(BuildContext context) {
    final ent = ref.watch(entitlementsProvider).value;
    final paid = ent != null && ent.premium && !ent.onTrial;
    final canTry = ent?.trialAvailable == true && !paid;
    final daysLeft = ent?.trialDaysLeft(ref.watch(clockProvider)());
    return Scaffold(
      appBar: AppBar(title: const Text('프리미엄')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          const PageTitle(
            '식단을 더 자유롭게\n챙겨 보세요',
            emoji: '⭐',
            padding: EdgeInsets.fromLTRB(20, 8, 20, 24),
          ),
          for (final (emoji, title, body) in _features)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.fill,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: AppEmoji(emoji, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TossTextStyle.t6(
                            color: AppColors.title,
                            weight: TossFontWeight.semiBold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          body,
                          style: TossTextStyle.st11(color: AppColors.sub),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          if (canTry || daysLeft != null) ...[
            _TrialCard(daysLeft: daysLeft),
            const SizedBox(height: 16),
          ],
          _plan(
            '연간',
            '${_offer(true)?.price ?? _won(_yearlyWon)} / 년',
            _perMonth(_offer(true)),
            yearly: true,
          ),
          _plan(
            '월간',
            '${_offer(false)?.price ?? _won(_monthlyWon)} / 월',
            null,
            yearly: false,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              '구독은 기간이 끝나기 24시간 전까지 해지하지 않으면 자동으로 갱신돼요. '
              '해지는 스토어 구독 관리에서 할 수 있어요.',
              style: TossTextStyle.st12(color: AppColors.hint),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.sub),
                onPressed: _busy ? null : _restore,
                child: const Text('구매 복원'),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.sub),
                onPressed: () => openLegal(context, LegalDoc.terms),
                child: const Text('이용약관'),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.sub),
                onPressed: () => openLegal(context, LegalDoc.privacy),
                child: const Text('개인정보처리방침'),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (canTry) ...[
              FilledButton(
                onPressed: _busy ? null : _startTrial,
                child: const Text('7일 무료로 써 보기'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : _buy,
                child: Text(_yearly ? '연간으로 시작하기' : '월간으로 시작하기'),
              ),
            ] else
              FilledButton(
                onPressed: _busy || paid ? null : _buy,
                child: Text(
                  paid
                      ? '프리미엄 이용 중'
                      : _yearly
                      ? '연간으로 시작하기'
                      : '월간으로 시작하기',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _plan(
    String name,
    String price,
    String? note, {
    required bool yearly,
  }) {
    final on = _yearly == yearly;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: AnimatedContainer(
        duration: TossDuration.fast,
        decoration: BoxDecoration(
          color: on ? AppColors.primaryWeak : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: on ? AppColors.primary : AppColors.line,
            width: on ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _yearly = yearly),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                Icon(
                  on ? Icons.check_circle : Icons.circle_outlined,
                  color: on ? AppColors.primary : TossColors.grey300,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TossTextStyle.t6(
                          color: AppColors.title,
                          weight: TossFontWeight.bold,
                        ),
                      ),
                      if (note != null)
                        Text(
                          note,
                          style: TossTextStyle.st11(color: AppColors.primary),
                        ),
                    ],
                  ),
                ),
                Text(
                  price,
                  style: TossTextStyle.t6(
                    color: AppColors.title,
                    weight: TossFontWeight.semiBold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 체험권 안내. [daysLeft]가 있으면 이미 체험 중이에요.
class _TrialCard extends StatelessWidget {
  const _TrialCard({this.daysLeft});

  final int? daysLeft;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.primaryWeak,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const AppEmoji('🎁', size: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  daysLeft == null ? '7일 체험권이 있어요' : '체험이 $daysLeft일 남았어요',
                  style: TossTextStyle.t6(
                    color: AppColors.title,
                    weight: TossFontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  wrapByWords(
                    daysLeft == null
                        ? '카드 없이 바로 써 보세요. 끝나도 저절로 결제되지 않아요.'
                        : '끝나면 무료로 돌아가고, 기록은 그대로 남아요.',
                  ),
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
