import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/storage/local_store.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../settings/settings_screen.dart' show entitlementsProvider;

/// AI 코치 열기 (구독). 구독이 아니면 구독 안내를 보여 줘요.
Future<void> openCoach(BuildContext context, WidgetRef ref) async {
  // 구독 정보를 아직 못 받았으면 기다려요 (받기 전에 누르면 구독 안내가 잘못 떠요).
  bool premium;
  try {
    premium = (await ref.read(entitlementsProvider.future)).premium;
  } catch (_) {
    premium = false;
  }
  if (!context.mounted) return;
  if (!premium) {
    await askUpgrade(
      context,
      'AI 코치 든든이는 구독에서 쓸 수 있어요. 오늘 식단과 기록을 보고 무엇이든 답해 드려요.',
      action: '구독 알아보기',
    );
    return;
  }
  await context.push('/coach');
}

/// 식단표 오른쪽 아래에 떠 있는 든든이 코치 버튼.
/// 목록을 내리면 숨고 올리면 다시 나와요. 처음 한 번은 말풍선으로 알려 줘요.
class CoachFabArea extends ConsumerStatefulWidget {
  const CoachFabArea({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  ConsumerState<CoachFabArea> createState() => _CoachFabAreaState();
}

class _CoachFabAreaState extends ConsumerState<CoachFabArea> {
  bool _shown = true;
  late bool _tip = !ref.read(localStoreProvider).getBool(Keys.coachTipSeen);

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is UserScrollNotification) {
      final shown = switch (n.direction) {
        ScrollDirection.reverse => false, // 아래로 내리는 중
        ScrollDirection.forward => true,
        ScrollDirection.idle => _shown,
      };
      if (shown != _shown) setState(() => _shown = shown);
    }
    return false;
  }

  void _hideTip() {
    if (!_tip) return;
    setState(() => _tip = false);
    ref.read(localStoreProvider).setBool(Keys.coachTipSeen, true);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
        if (widget.enabled)
          Positioned(
            right: 16,
            bottom: 16,
            child: AnimatedSlide(
              offset: _shown ? Offset.zero : const Offset(0, 1.6),
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              child: AnimatedOpacity(
                opacity: _shown ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (_tip) _Tip(onClose: _hideTip),
                    _FabButton(
                      onTap: () {
                        _hideTip();
                        openCoach(context, ref);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _FabButton extends StatelessWidget {
  const _FabButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '든든이 코치에게 묻기',
      child: Semantics(
        button: true,
        label: '든든이 코치에게 묻기',
        child: Material(
          color: Colors.white,
          shape: const CircleBorder(
            side: BorderSide(color: AppColors.primary, width: 2),
          ),
          elevation: 6,
          shadowColor: const Color(0x40000000),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: const SizedBox(
              width: 60,
              height: 60,
              child: Center(child: Mascot(mood: MascotMood.cheer, size: 50)),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onClose,
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: TossColors.grey900,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '식단 궁금한 거 물어보세요',
              style: TossTextStyle.st13(color: Colors.white),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.close, size: 14, color: TossColors.grey400),
          ],
        ),
      ),
    );
  }
}
