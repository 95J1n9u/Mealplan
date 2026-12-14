import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';

class _Page {
  const _Page(this.icon, this.title, this.body);
  final IconData icon;
  final String title;
  final String body;
}

const _pages = [
  _Page(
    Icons.track_changes,
    '목표만 넣으면\n일주일 식단이 나와요',
    '칼로리와 단백질·탄수화물·지방 목표에 맞춰 끼니마다 메뉴와 양을 정해 드려요.',
  ),
  _Page(
    Icons.swap_horiz,
    '마음에 안 들면 바꾸고,\n다르게 먹었으면 고쳐요',
    '메뉴를 바꾸거나 실제로 먹은 걸 적으면 남은 끼니의 양을 다시 맞춰요.',
  ),
  _Page(
    Icons.shopping_basket_outlined,
    '장보기 목록까지\n한 번에',
    '일주일치 재료를 진열대별로 묶고, 살 단위와 남는 양까지 알려 드려요.',
  ),
];

/// 1. 시작 안내: 소개 3장과 "의학적 조언이 아닙니다" 안내
class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key});

  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends ConsumerState<IntroScreen> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _pages.length - 1;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) {
                    final p = _pages[i];
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundColor: scheme.primaryContainer,
                          child: Icon(p.icon, size: 36, color: scheme.primary),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          p.title,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          p.body,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ],
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _pages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.all(4),
                      width: i == _index ? 20 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _index
                            ? scheme.primary
                            : scheme.outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  '이 앱의 식단은 일반적인 건강 관리를 위한 참고용이며 의학적 조언이 아닙니다. '
                  '질환이 있거나 임신 중이라면 의사·영양사와 먼저 상담하세요.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (last) {
                    ref.read(sessionProvider.notifier).finishIntro();
                  } else {
                    _controller.nextPage(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                    );
                  }
                },
                child: Text(last ? '시작하기' : '다음'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
