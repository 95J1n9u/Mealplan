import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 토스 스타일 로더 (스피너)
///
/// 다크모드를 지원하며, context.tossColors를 통해 적응형 색상을 사용합니다.
///
/// ```dart
/// TossLoader()
///
/// TossLoader(
///   size: 48,
///   color: TossColors.blue500,
/// )
///
/// TossLoader.small()
/// TossLoader.large()
/// ```
class TossLoader extends StatefulWidget {
  const TossLoader({
    super.key,
    this.size = 32,
    this.color,
    this.strokeWidth = 3,
  });

  /// 작은 로더 (20px)
  const TossLoader.small({
    super.key,
    this.color,
  })  : size = 20,
        strokeWidth = 2;

  /// 큰 로더 (48px)
  const TossLoader.large({
    super.key,
    this.color,
  })  : size = 48,
        strokeWidth = 4;

  final double size;
  final Color? color;
  final double strokeWidth;

  @override
  State<TossLoader> createState() => _TossLoaderState();
}

class _TossLoaderState extends State<TossLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: CircularProgressIndicator(
        strokeWidth: widget.strokeWidth,
        valueColor: AlwaysStoppedAnimation<Color>(
          widget.color ?? colors.primary,
        ),
      ),
    );
  }
}

/// 풀스크린 로더 오버레이
class TossFullScreenLoader extends StatelessWidget {
  const TossFullScreenLoader({
    super.key,
    this.message,
    this.backgroundColor,
    this.loaderColor,
  });

  final String? message;
  final Color? backgroundColor;
  final Color? loaderColor;

  /// 로더 표시
  static void show(
    BuildContext context, {
    String? message,
    Color? backgroundColor,
    Color? loaderColor,
  }) {
    final colors = context.tossColors;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: backgroundColor ?? colors.dimmedBackground,
      builder: (context) => TossFullScreenLoader(
        message: message,
        loaderColor: loaderColor,
      ),
    );
  }

  /// 로더 숨기기
  static void hide(BuildContext context) {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return PopScope(
      canPop: false,
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(TossSpacing.lg),
          decoration: BoxDecoration(
            color: colors.floatBackground,
            borderRadius: BorderRadius.circular(TossRadius.lg),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TossLoader.large(color: loaderColor),
              if (message != null) ...[
                const SizedBox(height: TossSpacing.md),
                Text(
                  message!,
                  style: TextStyle(
                    fontSize: 14,
                    color: colors.grey700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
