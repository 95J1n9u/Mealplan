import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../colors/toss_adaptive_colors.dart';
import 'toss_spacing.dart';
import 'toss_face_emoji.dart';
import 'gap.dart';

/// 결과 화면 타입
enum TossResultType {
  /// 성공
  success,

  /// 실패/에러
  error,

  /// 경고
  warning,

  /// 정보
  info,

  /// 빈 상태
  empty,

  /// 커스텀
  custom,
}

/// 토스 스타일 결과 화면
///
/// 작업 완료, 에러, 빈 상태 등을 표시하는 전체 화면 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// // 성공 결과
/// TossResult.success(
///   title: '송금 완료!',
///   description: '김토스님에게 50,000원을 보냈어요',
///   primaryAction: TossButton.primary(
///     onPressed: () => Navigator.pop(context),
///     child: Text('확인'),
///   ),
/// )
///
/// // 에러 결과
/// TossResult.error(
///   title: '송금 실패',
///   description: '잠시 후 다시 시도해주세요',
///   primaryAction: TossButton.primary(
///     onPressed: () => retry(),
///     child: Text('다시 시도'),
///   ),
/// )
///
/// // 빈 상태
/// TossResult.empty(
///   title: '아직 거래 내역이 없어요',
///   description: '첫 거래를 시작해보세요',
/// )
/// ```
class TossResult extends StatelessWidget {
  const TossResult({
    super.key,
    required this.title,
    this.description,
    this.type = TossResultType.custom,
    this.emoji,
    this.icon,
    this.iconColor,
    this.iconSize = 80,
    this.primaryAction,
    this.secondaryAction,
    this.content,
    this.backgroundColor,
    this.padding,
  });

  /// 성공 결과 화면
  factory TossResult.success({
    Key? key,
    required String title,
    String? description,
    String emoji = TossFaceEmojis.celebrate,
    Widget? primaryAction,
    Widget? secondaryAction,
    Widget? content,
  }) {
    return TossResult(
      key: key,
      title: title,
      description: description,
      type: TossResultType.success,
      emoji: emoji,
      primaryAction: primaryAction,
      secondaryAction: secondaryAction,
      content: content,
    );
  }

  /// 에러 결과 화면
  factory TossResult.error({
    Key? key,
    required String title,
    String? description,
    String emoji = TossFaceEmojis.sweat,
    Widget? primaryAction,
    Widget? secondaryAction,
    Widget? content,
  }) {
    return TossResult(
      key: key,
      title: title,
      description: description,
      type: TossResultType.error,
      emoji: emoji,
      primaryAction: primaryAction,
      secondaryAction: secondaryAction,
      content: content,
    );
  }

  /// 경고 결과 화면
  factory TossResult.warning({
    Key? key,
    required String title,
    String? description,
    String emoji = TossFaceEmojis.warning,
    Widget? primaryAction,
    Widget? secondaryAction,
    Widget? content,
  }) {
    return TossResult(
      key: key,
      title: title,
      description: description,
      type: TossResultType.warning,
      emoji: emoji,
      primaryAction: primaryAction,
      secondaryAction: secondaryAction,
      content: content,
    );
  }

  /// 정보 결과 화면
  factory TossResult.info({
    Key? key,
    required String title,
    String? description,
    String emoji = TossFaceEmojis.bulb,
    Widget? primaryAction,
    Widget? secondaryAction,
    Widget? content,
  }) {
    return TossResult(
      key: key,
      title: title,
      description: description,
      type: TossResultType.info,
      emoji: emoji,
      primaryAction: primaryAction,
      secondaryAction: secondaryAction,
      content: content,
    );
  }

  /// 빈 상태 화면
  factory TossResult.empty({
    Key? key,
    required String title,
    String? description,
    String emoji = TossFaceEmojis.mailbox,
    Widget? primaryAction,
    Widget? secondaryAction,
    Widget? content,
  }) {
    return TossResult(
      key: key,
      title: title,
      description: description,
      type: TossResultType.empty,
      emoji: emoji,
      primaryAction: primaryAction,
      secondaryAction: secondaryAction,
      content: content,
    );
  }

  /// 제목
  final String title;

  /// 설명
  final String? description;

  /// 결과 타입
  final TossResultType type;

  /// 이모지 (TossFace)
  final String? emoji;

  /// 아이콘 (이모지 대신 사용)
  final IconData? icon;

  /// 아이콘 색상
  final Color? iconColor;

  /// 아이콘/이모지 크기
  final double iconSize;

  /// 주요 액션 버튼
  final Widget? primaryAction;

  /// 보조 액션 버튼
  final Widget? secondaryAction;

  /// 추가 콘텐츠
  final Widget? content;

  /// 배경 색상
  final Color? backgroundColor;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  Color _getDefaultIconColor(TossAdaptiveColors colors) {
    switch (type) {
      case TossResultType.success:
        return colors.green500;
      case TossResultType.error:
        return colors.red500;
      case TossResultType.warning:
        return colors.orange500;
      case TossResultType.info:
        return colors.primary;
      case TossResultType.empty:
      case TossResultType.custom:
        return colors.grey500;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      width: double.infinity,
      color: backgroundColor ?? colors.background,
      padding: padding ??
          const EdgeInsets.symmetric(
            horizontal: TossSpacing.xl,
            vertical: TossSpacing.xxl,
          ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // 이모지 또는 아이콘
          if (emoji != null)
            TossFaceEmoji(
              emoji: emoji!,
              size: iconSize,
            )
          else if (icon != null)
            Icon(
              icon,
              size: iconSize,
              color: iconColor ?? _getDefaultIconColor(colors),
            ),

          Gap.lg,

          // 제목
          Text(
            title,
            style: TossTextStyle.t4(
              color: colors.grey900,
              weight: TossFontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),

          // 설명
          if (description != null) ...[
            Gap.sm,
            Text(
              description!,
              style: TossTextStyle.body(color: colors.grey500),
              textAlign: TextAlign.center,
            ),
          ],

          // 추가 콘텐츠
          if (content != null) ...[
            Gap.lg,
            content!,
          ],

          // 액션 버튼
          if (primaryAction != null || secondaryAction != null) ...[
            Gap.xl,
            SizedBox(
              width: double.infinity,
              child: Column(
                children: [
                  if (primaryAction != null)
                    SizedBox(
                      width: double.infinity,
                      child: primaryAction,
                    ),
                  if (secondaryAction != null) ...[
                    Gap.sm,
                    SizedBox(
                      width: double.infinity,
                      child: secondaryAction,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 결과 화면을 전체 페이지로 표시하는 래퍼
///
/// Scaffold와 AppBar를 포함한 완전한 결과 페이지를 생성합니다.
class TossResultPage extends StatelessWidget {
  const TossResultPage({
    super.key,
    required this.result,
    this.showAppBar = false,
    this.appBarTitle,
    this.onBack,
  });

  /// 결과 위젯
  final TossResult result;

  /// AppBar 표시 여부
  final bool showAppBar;

  /// AppBar 제목
  final String? appBarTitle;

  /// 뒤로가기 콜백
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Scaffold(
      backgroundColor: result.backgroundColor ?? colors.background,
      appBar: showAppBar
          ? AppBar(
              backgroundColor: result.backgroundColor ?? colors.background,
              surfaceTintColor: Colors.transparent,
              leading: onBack != null
                  ? IconButton(
                      icon: Icon(Icons.close, color: colors.grey700),
                      onPressed: onBack,
                    )
                  : null,
              title: appBarTitle != null
                  ? Text(
                      appBarTitle!,
                      style: TossTextStyle.t6(
                        color: colors.grey900,
                        weight: TossFontWeight.semiBold,
                      ),
                    )
                  : null,
              centerTitle: true,
            )
          : null,
      body: SafeArea(child: result),
    );
  }
}

/// 결과 화면 전용 애니메이션 래퍼
///
/// 성공/완료 시 바운스 애니메이션을 추가합니다.
class TossResultAnimated extends StatefulWidget {
  const TossResultAnimated({
    super.key,
    required this.result,
    this.animateEmoji = true,
    this.duration = const Duration(milliseconds: 600),
  });

  final TossResult result;
  final bool animateEmoji;
  final Duration duration;

  @override
  State<TossResultAnimated> createState() => _TossResultAnimatedState();
}

class _TossResultAnimatedState extends State<TossResultAnimated>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _scaleAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.elasticOut,
      ),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
      ),
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          width: double.infinity,
          color: widget.result.backgroundColor ?? colors.background,
          padding: widget.result.padding ??
              const EdgeInsets.symmetric(
                horizontal: TossSpacing.xl,
                vertical: TossSpacing.xxl,
              ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 애니메이션 이모지/아이콘
              if (widget.animateEmoji)
                Transform.scale(
                  scale: _scaleAnimation.value,
                  child: Opacity(
                    opacity: _fadeAnimation.value,
                    child: widget.result.emoji != null
                        ? TossFaceEmoji(
                            emoji: widget.result.emoji!,
                            size: widget.result.iconSize,
                          )
                        : widget.result.icon != null
                            ? Icon(
                                widget.result.icon,
                                size: widget.result.iconSize,
                                color: widget.result.iconColor,
                              )
                            : const SizedBox.shrink(),
                  ),
                ),

              Gap.lg,

              // 페이드인 콘텐츠
              Opacity(
                opacity: _fadeAnimation.value,
                child: Column(
                  children: [
                    Text(
                      widget.result.title,
                      style: TossTextStyle.t4(
                        color: colors.grey900,
                        weight: TossFontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (widget.result.description != null) ...[
                      Gap.sm,
                      Text(
                        widget.result.description!,
                        style: TossTextStyle.body(color: colors.grey500),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (widget.result.content != null) ...[
                      Gap.lg,
                      widget.result.content!,
                    ],
                    if (widget.result.primaryAction != null ||
                        widget.result.secondaryAction != null) ...[
                      Gap.xl,
                      SizedBox(
                        width: double.infinity,
                        child: Column(
                          children: [
                            if (widget.result.primaryAction != null)
                              SizedBox(
                                width: double.infinity,
                                child: widget.result.primaryAction,
                              ),
                            if (widget.result.secondaryAction != null) ...[
                              Gap.sm,
                              SizedBox(
                                width: double.infinity,
                                child: widget.result.secondaryAction,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
