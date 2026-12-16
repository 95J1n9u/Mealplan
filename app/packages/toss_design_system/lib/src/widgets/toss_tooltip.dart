import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 툴팁 위치
enum TossTooltipPosition {
  /// 상단
  top,

  /// 하단
  bottom,

  /// 좌측
  left,

  /// 우측
  right,
}

/// 토스 스타일 툴팁
///
/// 정보를 제공하는 툴팁 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossTooltip(
///   message: '이 버튼을 누르면 송금이 완료됩니다',
///   child: TossButton(text: '송금하기', onPressed: () {}),
/// )
///
/// TossTooltip.rich(
///   title: '안내',
///   message: '이 기능은 인증된 사용자만 사용할 수 있습니다.',
///   child: Icon(Icons.info_outline),
/// )
/// ```
class TossTooltip extends StatefulWidget {
  const TossTooltip({
    super.key,
    required this.message,
    required this.child,
    this.position = TossTooltipPosition.top,
    this.showArrow = true,
    this.backgroundColor,
    this.textColor,
    this.padding,
    this.maxWidth = 200,
    this.showOnTap = false,
    this.duration = const Duration(seconds: 3),
  });

  /// 리치 툴팁 (제목 포함)
  factory TossTooltip.rich({
    Key? key,
    required String title,
    required String message,
    required Widget child,
    TossTooltipPosition position = TossTooltipPosition.top,
    bool showOnTap = false,
  }) {
    return TossTooltip(
      key: key,
      message: message,
      child: _RichTooltipChild(
        title: title,
        message: message,
        position: position,
        showOnTap: showOnTap,
        child: child,
      ),
      position: position,
      showOnTap: showOnTap,
    );
  }

  /// 힌트 툴팁
  factory TossTooltip.hint({
    Key? key,
    required String message,
    required Widget child,
    TossTooltipPosition position = TossTooltipPosition.bottom,
  }) {
    return TossTooltip(
      key: key,
      message: message,
      child: child,
      position: position,
      showOnTap: true,
      duration: const Duration(seconds: 5),
    );
  }

  /// 메시지
  final String message;

  /// 자식 위젯
  final Widget child;

  /// 위치
  final TossTooltipPosition position;

  /// 화살표 표시
  final bool showArrow;

  /// 배경색
  final Color? backgroundColor;

  /// 텍스트 색상
  final Color? textColor;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 최대 너비
  final double maxWidth;

  /// 탭으로 표시
  final bool showOnTap;

  /// 표시 지속 시간
  final Duration duration;

  @override
  State<TossTooltip> createState() => _TossTooltipState();
}

class _TossTooltipState extends State<TossTooltip>
    with SingleTickerProviderStateMixin {
  final _overlayController = OverlayPortalController();
  final _link = LayerLink();
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: TossDuration.normal,
    );
    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _animationController, curve: TossCurves.ease),
    );
    _scaleAnimation = Tween<double>(begin: 0.95, end: 1).animate(
      CurvedAnimation(parent: _animationController, curve: TossCurves.ease),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _showTooltip() {
    _overlayController.show();
    _animationController.forward();

    if (widget.showOnTap) {
      Future.delayed(widget.duration, () {
        if (mounted && _overlayController.isShowing) {
          _hideTooltip();
        }
      });
    }
  }

  void _hideTooltip() {
    _animationController.reverse().then((_) {
      if (mounted) {
        _overlayController.hide();
      }
    });
  }

  Offset _getOffset() {
    switch (widget.position) {
      case TossTooltipPosition.top:
        return const Offset(0, -8);
      case TossTooltipPosition.bottom:
        return const Offset(0, 8);
      case TossTooltipPosition.left:
        return const Offset(-8, 0);
      case TossTooltipPosition.right:
        return const Offset(8, 0);
    }
  }

  Alignment _getTargetAnchor() {
    switch (widget.position) {
      case TossTooltipPosition.top:
        return Alignment.topCenter;
      case TossTooltipPosition.bottom:
        return Alignment.bottomCenter;
      case TossTooltipPosition.left:
        return Alignment.centerLeft;
      case TossTooltipPosition.right:
        return Alignment.centerRight;
    }
  }

  Alignment _getFollowerAnchor() {
    switch (widget.position) {
      case TossTooltipPosition.top:
        return Alignment.bottomCenter;
      case TossTooltipPosition.bottom:
        return Alignment.topCenter;
      case TossTooltipPosition.left:
        return Alignment.centerRight;
      case TossTooltipPosition.right:
        return Alignment.centerLeft;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final bgColor = widget.backgroundColor ?? colors.grey900;
    final txtColor = widget.textColor ?? Colors.white;

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _overlayController,
        overlayChildBuilder: (context) {
          return CompositedTransformFollower(
            link: _link,
            targetAnchor: _getTargetAnchor(),
            followerAnchor: _getFollowerAnchor(),
            offset: _getOffset(),
            child: AnimatedBuilder(
              animation: _animationController,
              builder: (context, child) {
                return FadeTransition(
                  opacity: _fadeAnimation,
                  child: ScaleTransition(
                    scale: _scaleAnimation,
                    child: child,
                  ),
                );
              },
              child: Material(
                color: Colors.transparent,
                child: GestureDetector(
                  onTap: _hideTooltip,
                  child: Container(
                    constraints: BoxConstraints(maxWidth: widget.maxWidth),
                    padding: widget.padding ??
                        const EdgeInsets.symmetric(
                          horizontal: TossSpacing.md,
                          vertical: TossSpacing.sm,
                        ),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: TossRadius.borderMd,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      widget.message,
                      style: TossTextStyle.caption(color: txtColor),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        child: widget.showOnTap
            ? GestureDetector(
                onTap: _overlayController.isShowing ? _hideTooltip : _showTooltip,
                child: widget.child,
              )
            : MouseRegion(
                onEnter: (_) => _showTooltip(),
                onExit: (_) => _hideTooltip(),
                child: widget.child,
              ),
      ),
    );
  }
}

/// 리치 툴팁 자식 (내부용)
class _RichTooltipChild extends StatelessWidget {
  const _RichTooltipChild({
    required this.title,
    required this.message,
    required this.position,
    required this.showOnTap,
    required this.child,
  });

  final String title;
  final String message;
  final TossTooltipPosition position;
  final bool showOnTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return child;
  }
}

/// 팝오버 (액션 포함 툴팁)
class TossPopover extends StatefulWidget {
  const TossPopover({
    super.key,
    required this.content,
    required this.child,
    this.position = TossTooltipPosition.bottom,
    this.showArrow = true,
    this.onShow,
    this.onHide,
  });

  /// 콘텐츠
  final Widget content;

  /// 자식 위젯
  final Widget child;

  /// 위치
  final TossTooltipPosition position;

  /// 화살표 표시
  final bool showArrow;

  /// 표시 콜백
  final VoidCallback? onShow;

  /// 숨김 콜백
  final VoidCallback? onHide;

  @override
  State<TossPopover> createState() => _TossPopoverState();
}

class _TossPopoverState extends State<TossPopover>
    with SingleTickerProviderStateMixin {
  final _overlayController = OverlayPortalController();
  final _link = LayerLink();
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: TossDuration.normal,
    );
    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _animationController, curve: TossCurves.ease),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void toggle() {
    if (_overlayController.isShowing) {
      hide();
    } else {
      show();
    }
  }

  void show() {
    _overlayController.show();
    _animationController.forward();
    widget.onShow?.call();
  }

  void hide() {
    _animationController.reverse().then((_) {
      if (mounted) {
        _overlayController.hide();
        widget.onHide?.call();
      }
    });
  }

  Offset _getOffset() {
    switch (widget.position) {
      case TossTooltipPosition.top:
        return const Offset(0, -8);
      case TossTooltipPosition.bottom:
        return const Offset(0, 8);
      case TossTooltipPosition.left:
        return const Offset(-8, 0);
      case TossTooltipPosition.right:
        return const Offset(8, 0);
    }
  }

  Alignment _getTargetAnchor() {
    switch (widget.position) {
      case TossTooltipPosition.top:
        return Alignment.topCenter;
      case TossTooltipPosition.bottom:
        return Alignment.bottomCenter;
      case TossTooltipPosition.left:
        return Alignment.centerLeft;
      case TossTooltipPosition.right:
        return Alignment.centerRight;
    }
  }

  Alignment _getFollowerAnchor() {
    switch (widget.position) {
      case TossTooltipPosition.top:
        return Alignment.bottomCenter;
      case TossTooltipPosition.bottom:
        return Alignment.topCenter;
      case TossTooltipPosition.left:
        return Alignment.centerRight;
      case TossTooltipPosition.right:
        return Alignment.centerLeft;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _overlayController,
        overlayChildBuilder: (context) {
          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: hide,
            child: Stack(
              children: [
                Positioned.fill(child: Container()),
                CompositedTransformFollower(
                  link: _link,
                  targetAnchor: _getTargetAnchor(),
                  followerAnchor: _getFollowerAnchor(),
                  offset: _getOffset(),
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: Material(
                      color: Colors.transparent,
                      child: GestureDetector(
                        onTap: () {}, // 내부 탭은 무시
                        child: Container(
                          decoration: BoxDecoration(
                            color: colors.background,
                            borderRadius: TossRadius.borderLg,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                            border: Border.all(color: colors.grey200),
                          ),
                          child: widget.content,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        child: GestureDetector(
          onTap: toggle,
          child: widget.child,
        ),
      ),
    );
  }
}

/// 코치마크 (온보딩 툴팁)
class TossCoachMark extends StatelessWidget {
  const TossCoachMark({
    super.key,
    required this.message,
    required this.child,
    this.title,
    this.position = TossTooltipPosition.bottom,
    this.onNext,
    this.onSkip,
    this.currentStep,
    this.totalSteps,
    this.nextLabel = '다음',
    this.skipLabel = '건너뛰기',
  });

  /// 메시지
  final String message;

  /// 자식 위젯
  final Widget child;

  /// 제목
  final String? title;

  /// 위치
  final TossTooltipPosition position;

  /// 다음 콜백
  final VoidCallback? onNext;

  /// 건너뛰기 콜백
  final VoidCallback? onSkip;

  /// 현재 단계
  final int? currentStep;

  /// 전체 단계
  final int? totalSteps;

  /// 다음 버튼 레이블
  final String nextLabel;

  /// 건너뛰기 버튼 레이블
  final String skipLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: position == TossTooltipPosition.bottom ? null : -120,
          bottom: position == TossTooltipPosition.bottom ? -120 : null,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.all(TossSpacing.md),
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: TossRadius.borderLg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title != null) ...[
                  Text(
                    title!,
                    style: TossTextStyle.body(
                      color: Colors.white,
                      weight: TossFontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  message,
                  style: TossTextStyle.caption(
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: TossSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (currentStep != null && totalSteps != null)
                      Text(
                        '$currentStep / $totalSteps',
                        style: TossTextStyle.caption(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    Row(
                      children: [
                        if (onSkip != null)
                          GestureDetector(
                            onTap: onSkip,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: TossSpacing.sm,
                                vertical: TossSpacing.xs,
                              ),
                              child: Text(
                                skipLabel,
                                style: TossTextStyle.caption(
                                  color: Colors.white.withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                          ),
                        if (onNext != null)
                          GestureDetector(
                            onTap: onNext,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: TossSpacing.md,
                                vertical: TossSpacing.xs,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: TossRadius.borderSm,
                              ),
                              child: Text(
                                nextLabel,
                                style: TossTextStyle.caption(
                                  color: colors.primary,
                                  weight: TossFontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 정보 툴팁 버튼
class TossInfoTooltip extends StatelessWidget {
  const TossInfoTooltip({
    super.key,
    required this.message,
    this.size = 18,
    this.position = TossTooltipPosition.top,
  });

  /// 메시지
  final String message;

  /// 아이콘 크기
  final double size;

  /// 위치
  final TossTooltipPosition position;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return TossTooltip(
      message: message,
      position: position,
      showOnTap: true,
      child: Icon(
        Icons.info_outline,
        size: size,
        color: colors.grey400,
      ),
    );
  }
}
