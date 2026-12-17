import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/auth/session.dart';
import '../../core/legal.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

class _Item {
  const _Item(this.type, this.title, this.detail, {this.required = true});
  final String type;
  final String title;
  final String detail;
  final bool required;
}

// 전문을 열어 볼 수 있는 동의 항목
const _docs = {'terms': LegalDoc.terms, 'privacy': LegalDoc.privacy};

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
        children: [
          const PageTitle(
            '식단을 만들기 전에\n동의가 필요해요',
            description: '필수 항목에 동의하면 바로 시작할 수 있어요.',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Material(
              color: AppColors.fill,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() => _agreed.updateAll((_, _) => !all)),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      _Check(on: all, size: 26),
                      const SizedBox(width: 12),
                      Text(
                        '모두 동의',
                        style: TossTextStyle.t5(
                          color: AppColors.title,
                          weight: TossFontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final i in _items)
            InkWell(
              onTap: () => setState(() => _agreed[i.type] = !_agreed[i.type]!),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 20, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Check(on: _agreed[i.type]!, size: 22, plain: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: i.required ? '[필수] ' : '[선택] ',
                                  style: TextStyle(
                                    color: i.required
                                        ? AppColors.primary
                                        : AppColors.hint,
                                  ),
                                ),
                                TextSpan(text: i.title),
                              ],
                            ),
                            style: TossTextStyle.t6(
                              color: AppColors.body,
                              weight: TossFontWeight.medium,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            i.detail,
                            style: TossTextStyle.st11(color: AppColors.sub),
                          ),
                        ],
                      ),
                    ),
                    if (_docs[i.type] case final doc?)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.sub,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => openLegal(context, doc),
                        child: const Text('보기'),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: _canGo && !_busy ? _submit : null,
          child: const Text('동의하고 계속'),
        ),
      ),
    );
  }
}

/// 동그란 체크 (모두 동의) 또는 체크 표시만 (항목)
class _Check extends StatelessWidget {
  const _Check({required this.on, required this.size, this.plain = false});

  final bool on;
  final double size;
  final bool plain;

  @override
  Widget build(BuildContext context) {
    if (plain) {
      return Icon(
        Icons.check,
        size: size,
        color: on ? AppColors.primary : TossColors.grey300,
      );
    }
    return AnimatedContainer(
      duration: TossDuration.fast,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: on ? AppColors.primary : TossColors.grey300,
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.check, size: size * 0.7, color: Colors.white),
    );
  }
}
