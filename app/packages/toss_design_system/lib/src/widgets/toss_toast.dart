import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../colors/toss_colors.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import 'toss_spacing.dart';

/// 토스트 위치
enum TossToastPosition { top, bottom }

/// 토스트 타입
enum TossToastType { normal, success, error, warning }

/// 토스트 액션 버튼 설정
class TossToastAction {
  const TossToastAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;
}

/// TossToast 위젯
///
/// 토스 스타일의 토스트 알림을 표시합니다.
///
/// ```dart
/// TossToast.show(
///   context,
///   message: '저장되었습니다',
/// );
///
/// TossToast.show(
///   context,
///   message: '송금이 완료되었습니다',
///   type: TossToastType.success,
///   icon: Icons.check_circle,
/// );
/// ```
class TossToast extends StatefulWidget {
  const TossToast({
    super.key,
    required this.message,
    this.type = TossToastType.normal,
    this.position = TossToastPosition.bottom,
    this.icon,
    this.action,
    this.duration = const Duration(milliseconds: 3000),
    this.onDismiss,
  });

  final String message;
  final TossToastType type;
  final TossToastPosition position;
  final IconData? icon;
  final TossToastAction? action;
  final Duration duration;
  final VoidCallback? onDismiss;

  static OverlayEntry? _current;

  /// 아래 알약을 이만큼 더 올린다 (앱이 정한다: 홈의 떠 있는 저장 버튼 위로)
  static double lift = 0;

  /// 토스트 표시 (기본 아래쪽 알약, 한 번에 하나. 캐빗 2026-12-14: 하단 탭·아래 버튼 위, 내용과 머리를 가리지 않게)
  static void show(
    BuildContext context, {
    required String message,
    TossToastType type = TossToastType.normal,
    TossToastPosition position = TossToastPosition.bottom,
    IconData? icon,
    TossToastAction? action,
    Duration? duration,
  }) {
    final overlay = Overlay.of(context);
    // 한 번에 하나만: 새 토스트가 뜨면 이전 것은 바로 치운다 (겹쳐 쌓여 버벅여 보이던 것)
    _current?.remove();
    _current = null;
    late OverlayEntry entry;

    // 액션이 있으면 duration을 5초로, 없으면 3초
    final effectiveDuration = duration ?? Duration(milliseconds: action != null ? 5000 : 3000);

    entry = OverlayEntry(
      builder: (context) => _TossToastOverlay(
        message: message,
        type: type,
        position: position,
        icon: icon,
        action: action,
        duration: effectiveDuration,
        onDismiss: () {
          if (identical(_current, entry)) _current = null;
          if (entry.mounted) entry.remove();
        },
      ),
    );

    _current = entry;
    overlay.insert(entry);
  }

  /// 성공 토스트
  static void success(
    BuildContext context, {
    required String message,
    TossToastPosition position = TossToastPosition.bottom,
    TossToastAction? action,
    Duration? duration,
  }) {
    show(
      context,
      message: message,
      type: TossToastType.success,
      position: position,
      icon: Icons.check_circle,
      action: action,
      duration: duration,
    );
  }

  /// 에러 토스트
  static void error(
    BuildContext context, {
    required String message,
    TossToastPosition position = TossToastPosition.bottom,
    TossToastAction? action,
    Duration? duration,
  }) {
    show(
      context,
      message: message,
      type: TossToastType.error,
      position: position,
      icon: Icons.error,
      action: action,
      duration: duration,
    );
  }

  /// 경고 토스트
  static void warning(
    BuildContext context, {
    required String message,
    TossToastPosition position = TossToastPosition.bottom,
    TossToastAction? action,
    Duration? duration,
  }) {
    show(
      context,
      message: message,
      type: TossToastType.warning,
      position: position,
      icon: Icons.warning,
      action: action,
      duration: duration,
    );
  }

  @override
  State<TossToast> createState() => _TossToastState();
}

class _TossToastState extends State<TossToast> {
  @override
  Widget build(BuildContext context) {
    return _TossToastContent(
      message: widget.message,
      type: widget.type,
      icon: widget.icon,
      action: widget.action,
      onActionPressed: widget.action?.onPressed,
    );
  }
}

/// 토스트 오버레이 위젯
class _TossToastOverlay extends StatefulWidget {
  const _TossToastOverlay({
    required this.message,
    required this.type,
    required this.position,
    this.icon,
    this.action,
    required this.duration,
    required this.onDismiss,
  });

  final String message;
  final TossToastType type;
  final TossToastPosition position;
  final IconData? icon;
  final TossToastAction? action;
  final Duration duration;
  final VoidCallback onDismiss;

  @override
  State<_TossToastOverlay> createState() => _TossToastOverlayState();
}

class _TossToastOverlayState extends State<_TossToastOverlay> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  Timer? _dismissTimer;
  double _dragOffset = 0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    // 들어올 때 220ms, 나갈 때 160ms. 투명도는 앞쪽에서 빨리 차오르게 (느린 시작 곡선이라 늦게 보이던 것)
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 160),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.6, curve: Curves.easeOut),
      reverseCurve: Curves.easeIn,
    );

    final slideBegin = widget.position == TossToastPosition.top ? const Offset(0, -0.4) : const Offset(0, 0.4);

    _slideAnimation = Tween<Offset>(begin: slideBegin, end: Offset.zero).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );

    _controller.forward();
    _startDismissTimer();
  }

  void _startDismissTimer() {
    _dismissTimer?.cancel();
    _dismissTimer = Timer(widget.duration, _dismiss);
  }

  bool _closing = false;

  void _dismiss() async {
    if (_closing) return;
    _closing = true;
    _dismissTimer?.cancel();
    await _controller.reverse();
    widget.onDismiss();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    setState(() {
      _isDragging = true;
      _dragOffset += details.delta.dy;
    });
  }

  void _onDragEnd(DragEndDetails details) {
    const threshold = 50.0;
    final velocity = details.velocity.pixelsPerSecond.dy;

    // 드래그 방향이 토스트 위치와 맞으면 닫기
    final shouldDismiss =
        widget.position == TossToastPosition.top ? (_dragOffset < -threshold || velocity < -500) : (_dragOffset > threshold || velocity > 500);

    if (shouldDismiss) {
      _dismiss();
    } else {
      setState(() {
        _isDragging = false;
        _dragOffset = 0;
      });
      _startDismissTimer();
    }
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final bottomPadding = mediaQuery.viewPadding.bottom;
    final topPadding = mediaQuery.viewPadding.top;
    final keyboard = mediaQuery.viewInsets.bottom;
    final top = widget.position == TossToastPosition.top;

    return Positioned(
      left: TossSpacing.md,
      right: TossSpacing.md,
      top: top ? topPadding + TossSpacing.md : null,
      // 아래 알약: 하단 탭(약 64)이나 화면 아래 큰 버튼(약 66) 위로. 자판이 있으면 자판 위로
      bottom: top ? null : (keyboard > 0 ? keyboard + 12 : bottomPadding + toastBottomGap + TossToast.lift),
      child: Center(
        child: RepaintBoundary(
          child: SlideTransition(
            position: _slideAnimation,
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: GestureDetector(
                onVerticalDragUpdate: _onDragUpdate,
                onVerticalDragEnd: _onDragEnd,
                child: Transform.translate(
                  offset: Offset(0, _isDragging ? _dragOffset : 0),
                  child: Semantics(
                    liveRegion: true,
                    container: true,
                    child: _TossToastContent(
                      message: widget.message,
                      type: widget.type,
                      icon: widget.icon,
                      action: widget.action,
                      onActionPressed: () {
                        widget.action?.onPressed();
                        _dismiss();
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 아래 알약이 화면 아래(안전 영역 위)에서 떨어지는 거리
const double toastBottomGap = 76;

/// 토스트 콘텐츠 위젯
class _TossToastContent extends StatelessWidget {
  const _TossToastContent({
    required this.message,
    required this.type,
    this.icon,
    this.action,
    this.onActionPressed,
  });

  final String message;
  final TossToastType type;
  final IconData? icon;
  final TossToastAction? action;
  final VoidCallback? onActionPressed;

  @override
  Widget build(BuildContext context) {
    // 짙은 회색 알약 + 흰 글자, 버튼 글자만 밝은 파랑 (캐빗 회색조 + 파랑 하나). 글자 길이만큼만 넓다.
    // 다크 모드는 뒤집는다: 밝은 알약 + 짙은 글자, 버튼 글자는 짙은 파랑 (검은 버튼이 밝아지는 것과 같은 규칙)
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(minHeight: 46, maxWidth: 360),
        padding: EdgeInsets.fromLTRB(18, 12, action != null ? 6 : 18, 12),
        decoration: BoxDecoration(
          color: dark ? const Color(0xF2ECEEF1) : const Color(0xEB191F28),
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [BoxShadow(color: Color(0x2E000000), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                message,
                style: TossTextStyle.label(color: dark ? const Color(0xFF111214) : TossColors.white, weight: TossFontWeight.semiBold).copyWith(fontSize: 14.5, height: 1.35),
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: 12),
              Container(width: 1, height: 16, color: dark ? const Color(0x24000000) : const Color(0x2EFFFFFF)),
              Semantics(
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onActionPressed,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Text(
                      action!.label,
                      style: TossTextStyle.label(color: dark ? const Color(0xFF1F6FE5) : const Color(0xFF6EA6FF), weight: TossFontWeight.bold).copyWith(fontSize: 14.5),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
