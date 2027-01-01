import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

/// 의견 종류 (서버 FEEDBACK_KINDS와 같아요) → 이름, 적는 칸의 예시
const _kinds = {
  'bug': ('불편해요', '어떤 화면에서 무엇이 안 됐는지 적어 주세요.'),
  'idea': ('이런 게 있으면 좋겠어요', '예: 아침도 도시락으로 만들어 주면 좋겠어요.'),
  'menu': ('메뉴·영양이 이상해요', '메뉴 이름과 이상한 점을 적어 주세요.'),
  'other': ('기타', '하고 싶은 말을 적어 주세요.'),
};

/// 의견 보내기: 종류를 고르고 적어서 서버로 바로 보내요.
class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  final _text = TextEditingController();
  String _kind = 'bug';
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(repositoryProvider)
          .sendFeedback(
            kind: _kind,
            text: _text.text.trim(),
            platform: Platform.isIOS ? 'ios' : 'android',
          );
      if (!mounted) return;
      showSnack(context, '의견을 보냈어요. 고마워요.');
      context.pop();
    } catch (e) {
      // 적은 글은 그대로 두고 다시 보낼 수 있게 해요
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('의견 보내기'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          PageTitle(
            '어떤 점을 알려 주실래요?',
            description: wrapByWords('적어 주신 의견을 읽고 앱을 고쳐요.'),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          ),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final MapEntry(:key, :value) in _kinds.entries)
                      PickChip(
                        label: value.$1,
                        on: key == _kind,
                        onTap: _busy ? null : () => setState(() => _kind = key),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _text,
                  enabled: !_busy,
                  maxLength: 1000,
                  minLines: 6,
                  maxLines: 12,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(hintText: _kinds[_kind]!.$2),
                ),
                const SizedBox(height: 8),
                Text(
                  wrapByWords(
                    '이름·전화번호 같은 개인정보는 적지 말아 주세요. '
                    '여기로는 답장을 드릴 수 없어요.',
                  ),
                  style: TossTextStyle.st12(color: AppColors.sub),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: _busy || _text.text.trim().isEmpty ? null : _send,
          child: Text(_busy ? '보내는 중' : '보내기'),
        ),
      ),
    );
  }
}
