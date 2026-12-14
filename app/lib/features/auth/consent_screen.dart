import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/repository.dart';
import '../../core/auth/session.dart';
import '../../core/ui/widgets.dart';

class _Item {
  const _Item(this.type, this.title, this.detail, {this.required = true});
  final String type;
  final String title;
  final String detail;
  final bool required;
}

const _items = [
  _Item('terms', '이용약관 동의', '서비스 이용 조건에 동의해요.'),
  _Item('privacy', '개인정보 수집·이용 동의', '로그인 정보와 식단 기록을 저장해요.'),
  _Item(
    'sensitive',
    '건강 관련 정보(식단 목표) 처리 동의',
    '칼로리·영양 목표, 알레르기를 식단을 만드는 데만 써요. 키·몸무게는 서버에 보내지 않아요.',
  ),
  _Item(
    'ai_transfer',
    'AI 식단 추천을 위한 정보 전송 (선택)',
    '목표 숫자와 선호만 이름 없이 AI(Anthropic)에 보내 메뉴를 고르게 해요. '
        '동의하지 않으면 규칙 기반으로 식단을 만들어요.',
    required: false,
  ),
];

/// 2. 로그인과 동의 (동의 부분)
class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key});

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  final Map<String, bool> _agreed = {for (final i in _items) i.type: false};
  bool _busy = false;

  bool get _canGo => _items.every((i) => !i.required || _agreed[i.type]!);

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(repositoryProvider);
      for (final i in _items) {
        await repo.setConsent(i.type, _agreed[i.type]!);
      }
      await ref.read(sessionProvider.notifier).consentsDone();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _agreed.values.every((v) => v);
    return Scaffold(
      appBar: AppBar(title: const Text('약관 동의')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: CheckboxListTile(
              value: all,
              onChanged: (v) =>
                  setState(() => _agreed.updateAll((_, _) => v ?? false)),
              title: const Text(
                '모두 동의',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final i in _items)
            CheckboxListTile(
              value: _agreed[i.type],
              onChanged: (v) => setState(() => _agreed[i.type] = v ?? false),
              title: Text('${i.required ? '[필수]' : '[선택]'} ${i.title}'),
              subtitle: Text(i.detail),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _canGo && !_busy ? _submit : null,
            child: const Text('동의하고 계속'),
          ),
        ),
      ),
    );
  }
}
