import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/ui/theme.dart';
import '../../core/ui/tossface.dart';
import '../../core/ui/widgets.dart';

/// 12. 구독 안내. 결제(RevenueCat) 연결은 M6에서 해요.
/// 가격은 명세의 임시값이에요 (월 4,900원, 연 39,000원, 확정 아님).
class PaywallScreen extends StatefulWidget {
  const PaywallScreen({super.key});

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  bool _yearly = true;

  static const _features = [
    ('📊', '한 달 식단', '4주치 식단과 주차별 장보기 목록'),
    ('📝', '무제한 바꾸기', '무료는 하루 3번까지'),
    ('🧠', 'AI 식단과 요청 메모', '무료는 첫 식단만 AI, 그 뒤로는 기본 식단이에요'),
    ('📦', '남은 재료 활용', '산 재료 중 남은 걸 다음 식단에 먼저 써요'),
  ];

  @override
  Widget build(BuildContext context) {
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
                    child: Tossface(emoji, size: 26),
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
          _plan('연간', '39,000원 / 년', '월 3,250원꼴', yearly: true),
          _plan('월간', '4,900원 / 월', null, yearly: false),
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
                onPressed: _todo,
                child: const Text('이용약관'),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.sub),
                onPressed: _todo,
                child: const Text('개인정보처리방침'),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: () => showSnack(context, '결제는 출시 준비(M6)에서 연결해요.'),
          child: Text(_yearly ? '연간으로 시작하기' : '월간으로 시작하기'),
        ),
      ),
    );
  }

  void _todo() => showSnack(context, '문서는 출시 준비(M6) 때 연결해요.');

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
