import 'package:material_ui/material_ui.dart';

import '../../core/ui/widgets.dart';

/// 12. 구독 안내. 결제(RevenueCat) 연결은 M6에서 해요.
/// 가격은 명세의 임시값이에요 (월 4,900원, 연 39,000원, 확정 아님).
class PaywallScreen extends StatelessWidget {
  const PaywallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const features = [
      (Icons.calendar_month, '한 달 식단', '4주치 식단과 주차별 장보기 목록'),
      (Icons.swap_horiz, '무제한 바꾸기', '무료는 하루 3번까지'),
      (Icons.auto_awesome, 'AI 식단과 요청 메모', '무료는 첫 식단만 AI, 그 뒤로는 기본 식단이에요'),
      (Icons.kitchen, '남은 재료 활용', '산 재료 중 남은 걸 다음 식단에 먼저 써요'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('프리미엄')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(Icons.workspace_premium, size: 56, color: scheme.primary),
          const SizedBox(height: 12),
          Text(
            '식단을 더 자유롭게',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 20),
          for (final (icon, title, body) in features)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                child: Icon(icon, color: scheme.primary),
              ),
              title: Text(title),
              subtitle: Text(body),
            ),
          const SizedBox(height: 16),
          _plan(context, '연간', '39,000원 / 년', '월 3,250원꼴', best: true),
          const SizedBox(height: 8),
          _plan(context, '월간', '4,900원 / 월', null),
          const SizedBox(height: 16),
          const Text(
            '구독은 기간이 끝나기 24시간 전까지 해지하지 않으면 자동으로 갱신돼요. '
            '해지는 스토어 구독 관리에서 할 수 있어요.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () => _todo(context),
                child: const Text('이용약관'),
              ),
              TextButton(
                onPressed: () => _todo(context),
                child: const Text('개인정보처리방침'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _todo(BuildContext context) =>
      showSnack(context, '문서는 출시 준비(M6) 때 연결해요.');

  Widget _plan(
    BuildContext context,
    String name,
    String price,
    String? note, {
    bool best = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: best ? scheme.primary : scheme.outlineVariant,
          width: best ? 2 : 1,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: note == null ? null : Text(note),
        trailing: Text(
          price,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        onTap: () => showSnack(context, '결제는 출시 준비(M6)에서 연결해요.'),
      ),
    );
  }
}
