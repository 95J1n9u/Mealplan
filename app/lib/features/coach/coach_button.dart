import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/storage/local_store.dart';
import '../../core/ui/mascot.dart';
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

/// 식단표 파란 머리 오른쪽 위의 든든이 코치 버튼 (새 식단 만들기 + 옆).
/// 화면을 따라다니며 글자를 가리지 않게 머리에 붙여 뒀어요 (2027-01-01 사용자 의견).
class CoachHeaderButton extends ConsumerWidget {
  const CoachHeaderButton({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Tooltip(
      message: '든든이 코치에게 묻기',
      child: Semantics(
        button: true,
        enabled: enabled,
        label: '든든이 코치에게 묻기',
        child: InkResponse(
          radius: 24,
          onTap: enabled
              ? () {
                  ref.read(localStoreProvider).setBool(Keys.coachTipSeen, true);
                  openCoach(context, ref);
                }
              : null,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Opacity(
                opacity: enabled ? 1 : 0.5,
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Mascot(mood: MascotMood.cheer, size: 30),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 처음 한 번만 머리 아래 오른쪽에 뜨는 말풍선. 누르거나 목록을 움직이면 사라져요.
class CoachTipArea extends ConsumerStatefulWidget {
  const CoachTipArea({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  ConsumerState<CoachTipArea> createState() => _CoachTipAreaState();
}

class _CoachTipAreaState extends ConsumerState<CoachTipArea> {
  late bool _tip = !ref.read(localStoreProvider).getBool(Keys.coachTipSeen);

  void _hide() {
    if (!_tip) return;
    setState(() => _tip = false);
    ref.read(localStoreProvider).setBool(Keys.coachTipSeen, true);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<UserScrollNotification>(
          onNotification: (_) {
            _hide();
            return false;
          },
          child: widget.child,
        ),
        if (_tip && widget.enabled)
          Positioned(
            // 머리의 버튼 줄(높이 44) 바로 아래. 날짜 줄 오른쪽 빈 곳이에요
            top: MediaQuery.paddingOf(context).top + 48,
            right: 64,
            child: _Tip(onClose: _hide),
          ),
      ],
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
