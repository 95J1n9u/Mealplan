import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../typography/toss_font_weight.dart';
import '../animations/toss_duration.dart';
import '../animations/toss_curves.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';
import 'toss_button.dart';

/// 모달 크기
enum TossModalSize {
  /// 작은 크기
  small,

  /// 중간 크기
  medium,

  /// 큰 크기
  large,

  /// 전체 화면
  fullScreen,
}

/// 토스 스타일 모달
///
/// 다이얼로그보다 더 많은 콘텐츠를 표시하는 모달 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// TossModal.show(
///   context: context,
///   title: '약관 동의',
///   child: TermsContent(),
/// )
///
/// TossModal.confirm(
///   context: context,
///   title: '정말 삭제하시겠어요?',
///   message: '삭제된 데이터는 복구할 수 없습니다.',
///   confirmText: '삭제',
///   onConfirm: () => delete(),
/// )
/// ```
class TossModal extends StatelessWidget {
  const TossModal({
    super.key,
    this.title,
    this.subtitle,
    required this.child,
    this.size = TossModalSize.medium,
    this.showCloseButton = true,
    this.onClose,
    this.actions,
    this.padding,
    this.scrollable = true,
  });

  /// 확인 모달
  static Future<bool?> confirm({
    required BuildContext context,
    required String title,
    String? message,
    String confirmText = '확인',
    String cancelText = '취소',
    VoidCallback? onConfirm,
    VoidCallback? onCancel,
    bool isDangerous = false,
  }) {
    return showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black54,
      transitionDuration: TossDuration.normal,
      pageBuilder: (context, animation, secondaryAnimation) {
        return _TossConfirmModal(
          title: title,
          message: message,
          confirmText: confirmText,
          cancelText: cancelText,
          onConfirm: onConfirm,
          onCancel: onCancel,
          isDangerous: isDangerous,
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: TossCurves.expo),
            ),
            child: child,
          ),
        );
      },
    );
  }

  /// 모달 표시
  static Future<T?> show<T>({
    required BuildContext context,
    String? title,
    String? subtitle,
    required Widget child,
    TossModalSize size = TossModalSize.medium,
    bool showCloseButton = true,
    List<Widget>? actions,
    bool barrierDismissible = true,
  }) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black54,
      transitionDuration: TossDuration.normal,
      pageBuilder: (context, animation, secondaryAnimation) {
        return TossModal(
          title: title,
          subtitle: subtitle,
          size: size,
          showCloseButton: showCloseButton,
          actions: actions,
          onClose: () => Navigator.of(context).pop(),
          child: child,
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.1),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(parent: animation, curve: TossCurves.expo),
            ),
            child: child,
          ),
        );
      },
    );
  }

  /// 바텀 시트 스타일 모달
  static Future<T?> showBottom<T>({
    required BuildContext context,
    String? title,
    required Widget child,
    bool showCloseButton = true,
    bool isDismissible = true,
    bool enableDrag = true,
    double? maxHeight,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _TossBottomModal(
          title: title,
          showCloseButton: showCloseButton,
          maxHeight: maxHeight,
          child: child,
        );
      },
    );
  }

  /// 제목
  final String? title;

  /// 부제목
  final String? subtitle;

  /// 콘텐츠
  final Widget child;

  /// 크기
  final TossModalSize size;

  /// 닫기 버튼 표시
  final bool showCloseButton;

  /// 닫기 콜백
  final VoidCallback? onClose;

  /// 액션 버튼들
  final List<Widget>? actions;

  /// 패딩
  final EdgeInsetsGeometry? padding;

  /// 스크롤 가능 여부
  final bool scrollable;

  double _getWidth(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    switch (size) {
      case TossModalSize.small:
        return screenWidth * 0.75;
      case TossModalSize.medium:
        return screenWidth * 0.85;
      case TossModalSize.large:
        return screenWidth * 0.95;
      case TossModalSize.fullScreen:
        return screenWidth;
    }
  }

  double? _getMaxHeight(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    switch (size) {
      case TossModalSize.small:
        return screenHeight * 0.4;
      case TossModalSize.medium:
        return screenHeight * 0.6;
      case TossModalSize.large:
        return screenHeight * 0.8;
      case TossModalSize.fullScreen:
        return screenHeight;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final isFullScreen = size == TossModalSize.fullScreen;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: _getWidth(context),
          constraints: BoxConstraints(
            maxHeight: _getMaxHeight(context) ?? double.infinity,
          ),
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: isFullScreen ? null : TossRadius.borderLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 헤더
              if (title != null || showCloseButton)
                _buildHeader(context),

              // 콘텐츠
              Flexible(
                child: scrollable
                    ? SingleChildScrollView(
                        padding: padding ?? const EdgeInsets.all(TossSpacing.lg),
                        child: child,
                      )
                    : Padding(
                        padding: padding ?? const EdgeInsets.all(TossSpacing.lg),
                        child: child,
                      ),
              ),

              // 액션 버튼
              if (actions != null && actions!.isNotEmpty)
                _buildActions(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      padding: const EdgeInsets.all(TossSpacing.lg),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.grey100),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    title!,
                    style: TossTextStyle.t3(
                      color: colors.grey900,
                      weight: TossFontWeight.bold,
                    ),
                  ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: TossTextStyle.body(color: colors.grey500),
                  ),
                ],
              ],
            ),
          ),
          if (showCloseButton)
            GestureDetector(
              onTap: onClose,
              child: Icon(
                Icons.close,
                color: colors.grey500,
                size: 24,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    final colors = context.tossColors;

    return Container(
      padding: const EdgeInsets.all(TossSpacing.lg),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: colors.grey100),
        ),
      ),
      child: Row(
        children: actions!
            .expand((action) => [action, const SizedBox(width: TossSpacing.sm)])
            .toList()
          ..removeLast(),
      ),
    );
  }
}

/// 확인 모달
class _TossConfirmModal extends StatelessWidget {
  const _TossConfirmModal({
    required this.title,
    this.message,
    required this.confirmText,
    required this.cancelText,
    this.onConfirm,
    this.onCancel,
    this.isDangerous = false,
  });

  final String title;
  final String? message;
  final String confirmText;
  final String cancelText;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;
  final bool isDangerous;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.85,
          padding: const EdgeInsets.all(TossSpacing.lg),
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: TossRadius.borderLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: TossTextStyle.t3(
                  color: colors.grey900,
                  weight: TossFontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              if (message != null) ...[
                const SizedBox(height: TossSpacing.sm),
                Text(
                  message!,
                  style: TossTextStyle.body(color: colors.grey600),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: TossSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: TossButton.secondary(
                        onPressed: () {
                          onCancel?.call();
                          Navigator.of(context).pop(false);
                        },
                        child: Text(cancelText),
                      ),
                    ),
                  ),
                  const SizedBox(width: TossSpacing.sm),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: isDangerous
                          ? TossButton.danger(
                              onPressed: () {
                                onConfirm?.call();
                                Navigator.of(context).pop(true);
                              },
                              child: Text(confirmText),
                            )
                          : TossButton.primary(
                              onPressed: () {
                                onConfirm?.call();
                                Navigator.of(context).pop(true);
                              },
                              child: Text(confirmText),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 바텀 모달
class _TossBottomModal extends StatelessWidget {
  const _TossBottomModal({
    this.title,
    required this.child,
    this.showCloseButton = true,
    this.maxHeight,
  });

  final String? title;
  final Widget child;
  final bool showCloseButton;
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      constraints: BoxConstraints(
        maxHeight: maxHeight ?? screenHeight * 0.9,
      ),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(20),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 핸들
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: TossSpacing.sm),
            decoration: BoxDecoration(
              color: colors.grey300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // 헤더
          if (title != null || showCloseButton)
            Padding(
              padding: const EdgeInsets.all(TossSpacing.lg),
              child: Row(
                children: [
                  if (title != null)
                    Expanded(
                      child: Text(
                        title!,
                        style: TossTextStyle.t3(
                          color: colors.grey900,
                          weight: TossFontWeight.bold,
                        ),
                      ),
                    ),
                  if (showCloseButton)
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Icon(
                        Icons.close,
                        color: colors.grey500,
                        size: 24,
                      ),
                    ),
                ],
              ),
            ),

          // 콘텐츠
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                TossSpacing.lg,
                0,
                TossSpacing.lg,
                TossSpacing.lg,
              ),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// 전체 화면 모달
class TossFullScreenModal extends StatelessWidget {
  const TossFullScreenModal({
    super.key,
    required this.title,
    required this.child,
    this.onClose,
    this.actions,
    this.showBackButton = true,
  });

  /// 모달 표시
  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    required Widget child,
    List<Widget>? actions,
    bool showBackButton = true,
  }) {
    return Navigator.of(context).push<T>(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) {
          return TossFullScreenModal(
            title: title,
            actions: actions,
            showBackButton: showBackButton,
            onClose: () => Navigator.of(context).pop(),
            child: child,
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(parent: animation, curve: TossCurves.expo),
            ),
            child: child,
          );
        },
        transitionDuration: TossDuration.slow,
      ),
    );
  }

  /// 제목
  final String title;

  /// 콘텐츠
  final Widget child;

  /// 닫기 콜백
  final VoidCallback? onClose;

  /// 액션 버튼들
  final List<Widget>? actions;

  /// 뒤로가기 버튼 표시
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        leading: showBackButton
            ? IconButton(
                icon: Icon(Icons.close, color: colors.grey900),
                onPressed: onClose,
              )
            : null,
        title: Text(
          title,
          style: TossTextStyle.t3(
            color: colors.grey900,
            weight: TossFontWeight.bold,
          ),
        ),
        centerTitle: true,
        actions: actions,
      ),
      body: child,
    );
  }
}

/// 이미지 뷰어 모달
class TossImageViewerModal extends StatefulWidget {
  const TossImageViewerModal({
    super.key,
    required this.images,
    this.initialIndex = 0,
    this.onClose,
  });

  /// 모달 표시
  static Future<void> show({
    required BuildContext context,
    required List<String> images,
    int initialIndex = 0,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (context, animation, secondaryAnimation) {
          return TossImageViewerModal(
            images: images,
            initialIndex: initialIndex,
            onClose: () => Navigator.of(context).pop(),
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: TossDuration.normal,
      ),
    );
  }

  /// 이미지 URL 목록
  final List<String> images;

  /// 초기 인덱스
  final int initialIndex;

  /// 닫기 콜백
  final VoidCallback? onClose;

  @override
  State<TossImageViewerModal> createState() => _TossImageViewerModalState();
}

class _TossImageViewerModalState extends State<TossImageViewerModal> {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 이미지 페이지뷰
          PageView.builder(
            controller: _pageController,
            itemCount: widget.images.length,
            onPageChanged: (index) {
              setState(() => _currentIndex = index);
            },
            itemBuilder: (context, index) {
              return InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: Center(
                  child: Image.network(
                    widget.images[index],
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return Icon(
                        Icons.broken_image,
                        size: 64,
                        color: colors.grey500,
                      );
                    },
                  ),
                ),
              );
            },
          ),

          // 닫기 버튼
          Positioned(
            top: MediaQuery.of(context).padding.top + TossSpacing.md,
            right: TossSpacing.md,
            child: GestureDetector(
              onTap: widget.onClose,
              child: Container(
                padding: const EdgeInsets.all(TossSpacing.sm),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.close,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
          ),

          // 페이지 인디케이터
          if (widget.images.length > 1)
            Positioned(
              bottom: MediaQuery.of(context).padding.bottom + TossSpacing.lg,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TossSpacing.md,
                    vertical: TossSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    '${_currentIndex + 1} / ${widget.images.length}',
                    style: TossTextStyle.caption(color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
