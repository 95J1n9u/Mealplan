import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

/// AI 코치 대화 (구독). 대화는 서버에 저장하지 않고 앱이 켜져 있는 동안만 기억해요.
class CoachChat extends Notifier<List<CoachMessage>> {
  @override
  List<CoachMessage> build() => const [];

  void add(CoachMessage m) => state = [...state, m];

  void clear() => state = const [];
}

final coachChatProvider = NotifierProvider<CoachChat, List<CoachMessage>>(
  CoachChat.new,
);

/// 처음 열었을 때 눌러서 바로 물어볼 말
const coachSuggestions = [
  '오늘 식단 분석해 줘',
  '저녁에 뭐 먹으면 좋을까?',
  '단백질을 더 채우려면?',
  '외식할 때 팁 알려 줘',
];

class CoachScreen extends ConsumerStatefulWidget {
  const CoachScreen({super.key});

  @override
  ConsumerState<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends ConsumerState<CoachScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: TossDuration.normal,
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _busy) return;
    final chat = ref.read(coachChatProvider.notifier);
    chat.add(CoachMessage(role: 'user', text: text));
    _input.clear();
    setState(() => _busy = true);
    _toBottom();
    try {
      final reply = await ref
          .read(repositoryProvider)
          .coachChat(ref.read(coachChatProvider));
      chat.add(reply);
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
      _toBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(coachChatProvider);
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('든든이 코치'),
        actions: [
          if (messages.isNotEmpty)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => ref.read(coachChatProvider.notifier).clear(),
              child: const Text('새 대화'),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                if (messages.isEmpty) _Intro(onPick: _send),
                for (final m in messages)
                  m.mine ? _MyBubble(m.text) : _CoachBubble(m),
                if (_busy) const _Thinking(),
              ],
            ),
          ),
          _InputBar(controller: _input, busy: _busy, onSend: _send),
        ],
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        children: [
          const Mascot(mood: MascotMood.cheer, size: 110),
          const SizedBox(height: 12),
          Text(
            '무엇이든 물어보세요',
            style: TossTextStyle.t4(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '오늘 식단과 먹은 기록을 보고 답해 드려요.\n'
            '열량·탄단지 숫자는 음식 DB 값만 써요.',
            textAlign: TextAlign.center,
            style: TossTextStyle.st11(color: AppColors.sub),
          ),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in coachSuggestions)
                ActionChip(label: Text(s), onPressed: () => onPick(s)),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            '든든이는 의사·영양사가 아니에요. 병이나 약에 관한 건 전문가와 상담해 주세요.',
            textAlign: TextAlign.center,
            style: TossTextStyle.st13(color: AppColors.hint),
          ),
        ],
      ),
    );
  }
}

class _MyBubble extends StatelessWidget {
  const _MyBubble(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(top: 12, left: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text, style: TossTextStyle.t6(color: Colors.white)),
      ),
    );
  }
}

/// **굵게**만 살려서 보여 줘요 (다른 마크다운은 쓰지 말라고 했어요)
List<TextSpan> boldSpans(String text, TextStyle base) {
  final spans = <TextSpan>[];
  final parts = text.split('**');
  for (var i = 0; i < parts.length; i++) {
    if (parts[i].isEmpty) continue;
    spans.add(
      TextSpan(
        text: parts[i],
        style: i.isOdd ? base.copyWith(fontWeight: FontWeight.w700) : base,
      ),
    );
  }
  return spans;
}

class _CoachBubble extends StatelessWidget {
  const _CoachBubble(this.m);

  final CoachMessage m;

  @override
  Widget build(BuildContext context) {
    final base = TossTextStyle.t6(color: AppColors.title);
    return Padding(
      padding: const EdgeInsets.only(top: 16, right: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CoachName(),
          if (m.used.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final u in m.used)
              Padding(
                padding: const EdgeInsets.only(left: 4, top: 2),
                child: Row(
                  children: [
                    const Icon(
                      Icons.restaurant_menu,
                      size: 14,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 6),
                    Text(u, style: TossTextStyle.st13(color: AppColors.sub)),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text.rich(TextSpan(children: boldSpans(m.text, base))),
          ),
        ],
      ),
    );
  }
}

class _CoachName extends StatelessWidget {
  const _CoachName();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Mascot(size: 32),
        const SizedBox(width: 6),
        Text(
          '든든이',
          style: TossTextStyle.st12(
            color: AppColors.body,
            weight: TossFontWeight.semiBold,
          ),
        ),
      ],
    );
  }
}

class _Thinking extends StatelessWidget {
  const _Thinking();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CoachName(),
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Text(
                '식단을 살펴보고 있어요',
                style: TossTextStyle.st11(color: AppColors.sub),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.busy,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool busy;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                maxLength: 500,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: onSend,
                decoration: const InputDecoration(
                  hintText: '든든이에게 물어보세요',
                  counterText: '',
                ),
              ),
            ),
            IconButton(
              tooltip: '보내기',
              onPressed: busy ? null : () => onSend(controller.text),
              icon: const Icon(Icons.arrow_upward_rounded),
              color: AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }
}
