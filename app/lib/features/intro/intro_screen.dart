import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/auth/session.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/mascot.dart';

class _Page {
  const _Page(this.mood, this.title, this.body);
  final MascotMood mood;
  final String title;
  final String body;
}

const _pages = [
  _Page(
    MascotMood.cheer,
    '목표만 넣으면\n식단이 나와요',
    '칼로리와 탄수화물·단백질·지방 목표에 맞춰\n끼니마다 메뉴와 양을 정해 드려요.',
  ),
  _Page(
    MascotMood.basic,
    '마음에 안 들면 바꾸고,\n다르게 먹었으면 고쳐요',
    '먹은 걸 적으면 오늘 합계를 다시 계산하고,\n안 먹은 끼니의 재료는 내일부터 먼저 써요.',
  ),
  _Page(
    MascotMood.proud,
    '장보기 목록까지\n한 번에 챙겨요',
    '적은 재료로 여러 메뉴를 만들고,\n살 단위와 남는 양까지 알려 드려요.',
  ),
];

/// 1. 시작 안내: 소개 3장과 "의학적 조언이 아니에요" 안내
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
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final p = _pages[i];
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(24, 56, 24, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.title,
                          style: TossTextStyle.t2(
                            color: AppColors.title,
                            weight: TossFontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          p.body,
                          style: TossTextStyle.t6(color: AppColors.sub),
                        ),
                        const Spacer(),
                        Center(child: Mascot(mood: p.mood, size: 200)),
                        const Spacer(),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _pages.length; i++)
                  AnimatedContainer(
                    duration: TossDuration.normal,
                    curve: TossCurves.expo,
                    margin: const EdgeInsets.all(3),
                    width: i == _index ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _index ? AppColors.title : TossColors.grey300,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Text(
                '이 앱의 식단은 일반적인 건강 관리를 위한 참고용이고 의학적 조언이 아니에요. '
                '질환이 있거나 임신 중이라면 의사·영양사와 먼저 상담해 주세요.',
                textAlign: TextAlign.center,
                style: TossTextStyle.st12(color: AppColors.hint),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: FilledButton(
                onPressed: () {
                  if (last) {
                    ref.read(sessionProvider.notifier).finishIntro();
                  } else {
                    _controller.nextPage(
                      duration: TossDuration.normal,
                      curve: TossCurves.expo,
                    );
                  }
                },
                child: Text(last ? '시작하기' : '다음'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
