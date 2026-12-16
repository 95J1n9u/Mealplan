import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 토스 스타일 스켈레톤 로딩
///
/// 콘텐츠 로딩 중 플레이스홀더로 사용되는 스켈레톤 컴포넌트입니다.
/// 시머(shimmer) 애니메이션으로 로딩 상태를 표현합니다.
///
/// ## 사용 예시
///
/// ```dart
/// // 기본 사각형 스켈레톤
/// TossSkeleton(width: 200, height: 20)
///
/// // 원형 스켈레톤 (아바타)
/// TossSkeleton.circle(size: 48)
///
/// // 텍스트 라인 스켈레톤
/// TossSkeleton.text(lines: 3)
///
/// // 프로필 카드 스켈레톤
/// TossSkeleton.card()
///
/// // 리스트 아이템 스켈레톤
/// TossSkeleton.listItem()
/// ```
class TossSkeleton extends StatefulWidget {
  const TossSkeleton({
    super.key,
    this.width,
    this.height = 16,
    this.borderRadius,
    this.animate = true,
    this.baseColor,
    this.highlightColor,
  });

  /// 원형 스켈레톤 (아바타용)
  const factory TossSkeleton.circle({
    Key? key,
    double size,
    bool animate,
    Color? baseColor,
    Color? highlightColor,
  }) = _CircleSkeleton;

  /// 텍스트 라인 스켈레톤
  const factory TossSkeleton.text({
    Key? key,
    int lines,
    double lineHeight,
    double spacing,
    double lastLineWidth,
    bool animate,
    Color? baseColor,
    Color? highlightColor,
  }) = _TextSkeleton;

  /// 프로필 카드 스켈레톤
  const factory TossSkeleton.card({
    Key? key,
    bool showAvatar,
    bool showSubtitle,
    bool animate,
  }) = _CardSkeleton;

  /// 리스트 아이템 스켈레톤
  const factory TossSkeleton.listItem({
    Key? key,
    bool showLeading,
    bool showTrailing,
    bool showSubtitle,
    bool animate,
  }) = _ListItemSkeleton;

  /// 이미지 스켈레톤
  const factory TossSkeleton.image({
    Key? key,
    double? width,
    double? height,
    double aspectRatio,
    BorderRadiusGeometry? borderRadius,
    bool animate,
  }) = _ImageSkeleton;

  /// 스켈레톤 너비
  final double? width;

  /// 스켈레톤 높이
  final double? height;

  /// 모서리 둥글기
  final BorderRadiusGeometry? borderRadius;

  /// 애니메이션 활성화 여부
  final bool animate;

  /// 기본 색상
  final Color? baseColor;

  /// 하이라이트 색상
  final Color? highlightColor;

  @override
  State<TossSkeleton> createState() => _TossSkeletonState();
}

class _TossSkeletonState extends State<TossSkeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _animation = Tween<double>(begin: -2, end: 2).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );

    if (widget.animate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(TossSkeleton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final baseColor = widget.baseColor ?? colors.grey100;
    final highlightColor = widget.highlightColor ?? colors.grey50;

    if (!widget.animate) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: baseColor,
          borderRadius: widget.borderRadius ?? TossRadius.borderSm,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius ?? TossRadius.borderSm,
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                baseColor,
                highlightColor,
                baseColor,
              ],
              stops: [
                0.0,
                ((_animation.value + 2) / 4).clamp(0.0, 1.0),
                1.0,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 원형 스켈레톤
class _CircleSkeleton extends TossSkeleton {
  const _CircleSkeleton({
    super.key,
    this.size = 48,
    super.animate = true,
    super.baseColor,
    super.highlightColor,
  }) : super(width: size, height: size);

  final double size;

  @override
  State<TossSkeleton> createState() => _CircleSkeletonState();
}

class _CircleSkeletonState extends _TossSkeletonState {
  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final circleWidget = widget as _CircleSkeleton;
    final baseColor = widget.baseColor ?? colors.grey100;
    final highlightColor = widget.highlightColor ?? colors.grey50;

    if (!widget.animate) {
      return Container(
        width: circleWidget.size,
        height: circleWidget.size,
        decoration: BoxDecoration(
          color: baseColor,
          shape: BoxShape.circle,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Container(
          width: circleWidget.size,
          height: circleWidget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                baseColor,
                highlightColor,
                baseColor,
              ],
              stops: [
                0.0,
                ((_animation.value + 2) / 4).clamp(0.0, 1.0),
                1.0,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 텍스트 라인 스켈레톤
class _TextSkeleton extends TossSkeleton {
  const _TextSkeleton({
    super.key,
    this.lines = 3,
    this.lineHeight = 16,
    this.spacing = 8,
    this.lastLineWidth = 0.6,
    super.animate = true,
    super.baseColor,
    super.highlightColor,
  }) : super(height: lineHeight);

  final int lines;
  final double lineHeight;
  final double spacing;
  final double lastLineWidth;

  @override
  State<TossSkeleton> createState() => _TextSkeletonState();
}

class _TextSkeletonState extends _TossSkeletonState {
  @override
  Widget build(BuildContext context) {
    final textWidget = widget as _TextSkeleton;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: List.generate(textWidget.lines, (index) {
        final isLast = index == textWidget.lines - 1;
        return Padding(
          padding: EdgeInsets.only(
            bottom: isLast ? 0 : textWidget.spacing,
          ),
          child: FractionallySizedBox(
            widthFactor: isLast ? textWidget.lastLineWidth : 1.0,
            child: TossSkeleton(
              height: textWidget.lineHeight,
              animate: widget.animate,
              baseColor: widget.baseColor,
              highlightColor: widget.highlightColor,
            ),
          ),
        );
      }),
    );
  }
}

/// 프로필 카드 스켈레톤
class _CardSkeleton extends TossSkeleton {
  const _CardSkeleton({
    super.key,
    this.showAvatar = true,
    this.showSubtitle = true,
    super.animate = true,
  });

  final bool showAvatar;
  final bool showSubtitle;

  @override
  State<TossSkeleton> createState() => _CardSkeletonState();
}

class _CardSkeletonState extends _TossSkeletonState {
  @override
  Widget build(BuildContext context) {
    final cardWidget = widget as _CardSkeleton;

    return Row(
      children: [
        if (cardWidget.showAvatar) ...[
          TossSkeleton.circle(
            size: 48,
            animate: widget.animate,
          ),
          const SizedBox(width: TossSpacing.smMd),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              TossSkeleton(
                width: 120,
                height: 18,
                animate: widget.animate,
              ),
              if (cardWidget.showSubtitle) ...[
                const SizedBox(height: TossSpacing.xs),
                TossSkeleton(
                  width: 180,
                  height: 14,
                  animate: widget.animate,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 리스트 아이템 스켈레톤
class _ListItemSkeleton extends TossSkeleton {
  const _ListItemSkeleton({
    super.key,
    this.showLeading = true,
    this.showTrailing = false,
    this.showSubtitle = true,
    super.animate = true,
  });

  final bool showLeading;
  final bool showTrailing;
  final bool showSubtitle;

  @override
  State<TossSkeleton> createState() => _ListItemSkeletonState();
}

class _ListItemSkeletonState extends _TossSkeletonState {
  @override
  Widget build(BuildContext context) {
    final listWidget = widget as _ListItemSkeleton;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TossSpacing.md,
        vertical: TossSpacing.smMd,
      ),
      child: Row(
        children: [
          if (listWidget.showLeading) ...[
            TossSkeleton.circle(
              size: 44,
              animate: widget.animate,
            ),
            const SizedBox(width: TossSpacing.smMd),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                TossSkeleton(
                  height: 16,
                  animate: widget.animate,
                ),
                if (listWidget.showSubtitle) ...[
                  const SizedBox(height: TossSpacing.xs),
                  FractionallySizedBox(
                    widthFactor: 0.7,
                    child: TossSkeleton(
                      height: 14,
                      animate: widget.animate,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (listWidget.showTrailing) ...[
            const SizedBox(width: TossSpacing.smMd),
            TossSkeleton(
              width: 60,
              height: 16,
              animate: widget.animate,
            ),
          ],
        ],
      ),
    );
  }
}

/// 이미지 스켈레톤
class _ImageSkeleton extends TossSkeleton {
  const _ImageSkeleton({
    super.key,
    super.width,
    super.height,
    this.aspectRatio = 16 / 9,
    super.borderRadius,
    super.animate = true,
  });

  final double aspectRatio;

  @override
  State<TossSkeleton> createState() => _ImageSkeletonState();
}

class _ImageSkeletonState extends _TossSkeletonState {
  @override
  Widget build(BuildContext context) {
    final imageWidget = widget as _ImageSkeleton;
    final colors = context.tossColors;
    final baseColor = widget.baseColor ?? colors.grey100;
    final highlightColor = widget.highlightColor ?? colors.grey50;

    Widget skeleton;

    if (!widget.animate) {
      skeleton = Container(
        width: imageWidget.width,
        height: imageWidget.height,
        decoration: BoxDecoration(
          color: baseColor,
          borderRadius: imageWidget.borderRadius ?? TossRadius.borderMd,
        ),
        child: Icon(
          Icons.image_outlined,
          color: colors.grey300,
          size: 32,
        ),
      );
    } else {
      skeleton = AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          return Container(
            width: imageWidget.width,
            height: imageWidget.height,
            decoration: BoxDecoration(
              borderRadius: imageWidget.borderRadius ?? TossRadius.borderMd,
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  baseColor,
                  highlightColor,
                  baseColor,
                ],
                stops: [
                  0.0,
                  ((_animation.value + 2) / 4).clamp(0.0, 1.0),
                  1.0,
                ],
              ),
            ),
            child: Icon(
              Icons.image_outlined,
              color: colors.grey300,
              size: 32,
            ),
          );
        },
      );
    }

    if (imageWidget.width == null && imageWidget.height == null) {
      return AspectRatio(
        aspectRatio: imageWidget.aspectRatio,
        child: skeleton,
      );
    }

    return skeleton;
  }
}
