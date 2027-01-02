import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../api/api_client.dart';
import '../models/models.dart';
import 'theme.dart';
import 'emoji.dart';

String fmt(double v) => v.round().toString();

/// 몸무게: 소수 한 자리, .0은 빼요 (72, 72.5)
String fmtKg(double v) =>
    v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

String weekdayKo(DateTime d) => _weekdays[d.weekday - 1];

String mdKo(DateTime d) => '${d.month}/${d.day}';

/// 식단 기간 이름: days3 → 3일, week → 7일, month(예전 식단) → 한 달
String periodKo(String period) => switch (period) {
  'days3' => '3일',
  'month' => '한 달',
  _ => '7일',
};

/// 화면 맨 위 큰 제목과 짧은 설명 (토스식 한 화면 한 가지 일)
class PageTitle extends StatelessWidget {
  const PageTitle(
    this.title, {
    super.key,
    this.description,
    this.emoji,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 24),
  });

  final String title;
  final String? description;
  final String? emoji;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (emoji != null) ...[
            AppEmoji(emoji!, size: 48),
            const SizedBox(height: 16),
          ],
          Text(
            title,
            style: TossTextStyle.t3(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          if (description != null) ...[
            const SizedBox(height: 8),
            Text(description!, style: TossTextStyle.t6(color: AppColors.sub)),
          ],
        ],
      ),
    );
  }
}

/// 아래에 버튼 줄이 없는 화면의 목록 끝 여백. 휴대폰 아래 버튼 줄(뒤로·홈)만큼 더 띄워서
/// 마지막 글자가 그 밑에 가려지지 않게 해요.
double bottomGap(BuildContext context, [double gap = 24]) =>
    gap + MediaQuery.paddingOf(context).bottom;

/// 회색 배경 위에 올리는 흰 카드
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(20, 20, 20, 20),
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 12),
    this.onTap,
  });

  final Widget child;
  final String? title;
  final Widget? trailing;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    title!,
                    style: TossTextStyle.t5(
                      color: AppColors.title,
                      weight: TossFontWeight.bold,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
    return Padding(
      padding: margin,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? body : InkWell(onTap: onTap, child: body),
      ),
    );
  }
}

/// 작은 회색 소제목 (목록 묶음 이름)
class SectionLabel extends StatelessWidget {
  const SectionLabel(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.fromLTRB(20, 24, 20, 8),
  });

  final String text;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Text(
      text,
      style: TossTextStyle.st11(
        color: AppColors.hint,
        weight: TossFontWeight.semiBold,
      ),
    ),
  );
}

/// 화면 아래에 붙는 주 버튼 자리 (Scaffold.bottomNavigationBar에 넣어요)
class BottomCta extends StatelessWidget {
  const BottomCta({super.key, required this.child, this.top});

  final Widget child;

  /// 버튼 위 한 줄 안내 같은 것
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (top != null) ...[top!, const SizedBox(height: 8)],
            child,
          ],
        ),
      ),
    );
  }
}

/// 연한 회색 안내 상자. 앞에 이모지나 아이콘을 둘 수 있어요.
class NoticeBox extends StatelessWidget {
  const NoticeBox(
    this.text, {
    super.key,
    this.emoji,
    this.icon,
    this.tone = NoticeTone.neutral,
    this.child,
    this.leading,
  });

  /// 이모지·아이콘 대신 앞에 둘 위젯 (든든이 등)
  final Widget? leading;
  final String text;
  final String? emoji;
  final IconData? icon;
  final NoticeTone tone;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      NoticeTone.neutral => (TossColors.grey50, TossColors.grey700),
      NoticeTone.info => (AppColors.primaryWeak, TossColors.blue700),
      NoticeTone.warning => (TossColors.orange50, TossColors.grey800),
      NoticeTone.danger => (TossColors.red50, TossColors.red700),
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 10),
          ] else if (emoji != null) ...[
            AppEmoji(emoji!, size: 22),
            const SizedBox(width: 10),
          ] else if (icon != null) ...[
            Icon(icon, size: 20, color: fg),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: TossTextStyle.st10(color: fg)),
                ?child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum NoticeTone { neutral, info, warning, danger }

/// 비어 있을 때 보여주는 가운데 안내 (이모지 + 제목 + 설명 + 버튼)
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.emoji = '',
    required this.title,
    this.description,
    this.action,
    this.art,
  });

  final String emoji;

  /// 이모지 대신 크게 보여줄 그림 (든든이 등)
  final Widget? art;
  final String title;
  final String? description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            art ?? AppEmoji(emoji, size: 64),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TossTextStyle.t4(
                color: AppColors.title,
                weight: TossFontWeight.bold,
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: 8),
              Text(
                description!,
                textAlign: TextAlign.center,
                style: TossTextStyle.t6(color: AppColors.sub),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 28), action!],
          ],
        ),
      ),
    );
  }
}

/// "1,820kcal · 탄 205g · 단 112g · 지 54g" 한 줄 (탄단지 순서)
/// 열량을 바로 옆에 이미 보여 주는 곳에서는 [showKcal]을 꺼요.
class MacroLine extends StatelessWidget {
  const MacroLine(this.n, {super.key, this.style, this.showKcal = true});

  final Nutrition n;
  final TextStyle? style;
  final bool showKcal;

  @override
  Widget build(BuildContext context) {
    final s = style ?? TossTextStyle.st11(color: AppColors.sub);
    return Wrap(
      spacing: 10,
      runSpacing: 2,
      children: [
        if (showKcal)
          Text(
            '${fmt(n.kcal)}kcal',
            style: s.copyWith(
              color: AppColors.body,
              fontWeight: TossFontWeight.semiBold,
            ),
          ),
        _dot('탄', n.carbG, MacroColors.carb, s),
        _dot('단', n.proteinG, MacroColors.protein, s),
        _dot('지', n.fatG, MacroColors.fat, s),
      ],
    );
  }

  Widget _dot(String label, double v, Color c, TextStyle s) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text('$label ${fmt(v)}g', style: s),
    ],
  );
}

/// 목표 대비 하루 합계 막대 4개
///
/// 막대 끝이 목표(100%)예요. 목표보다 적으면 덜 차고, 넘으면 꽉 찬 뒤 숫자를 주황으로 보여줘요.
/// eaten을 주면 먹은 양은 진하게, 남은 계획은 연하게 그려서 하루 동안 막대가 차오르는 게 보여요.
class TargetBars extends StatelessWidget {
  const TargetBars({
    super.key,
    required this.totals,
    required this.targets,
    this.eaten,
  });

  final Nutrition totals;
  final Nutrition targets;

  /// 먹음으로 표시한 끼니의 합계. 없으면 계획 합계만 진하게 그려요.
  final Nutrition? eaten;

  @override
  Widget build(BuildContext context) {
    final e = eaten;
    return Column(
      children: [
        _bar(
          '열량',
          totals.kcal,
          e?.kcal,
          targets.kcal,
          'kcal',
          MacroColors.kcal,
        ),
        _bar(
          '탄수화물',
          totals.carbG,
          e?.carbG,
          targets.carbG,
          'g',
          MacroColors.carb,
        ),
        _bar(
          '단백질',
          totals.proteinG,
          e?.proteinG,
          targets.proteinG,
          'g',
          MacroColors.protein,
        ),
        _bar('지방', totals.fatG, e?.fatG, targets.fatG, 'g', MacroColors.fat),
      ],
    );
  }

  Widget _bar(
    String label,
    double v,
    double? eatenV,
    double target,
    String unit,
    Color color,
  ) {
    final planned = targetFill(v, target);
    final done = eatenV == null ? planned : targetFill(eatenV, target);
    final over = target > 0 && v > target * overTargetRatio;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TossTextStyle.st11(color: AppColors.sub),
                ),
              ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: fmt(v),
                      style: TossTextStyle.st11(
                        color: over ? TossColors.orange500 : AppColors.title,
                        weight: TossFontWeight.semiBold,
                      ),
                    ),
                    TextSpan(
                      text: ' / ${fmt(target)}$unit',
                      style: TossTextStyle.st11(color: AppColors.hint),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: AppColors.fill),
                  _fill(planned, color.withValues(alpha: 0.3)),
                  _fill(done, color),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fill(double widthFactor, Color color) => Align(
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: widthFactor,
      heightFactor: 1,
      child: ColoredBox(color: color),
    ),
  );
}

/// 목표보다 이만큼 넘으면 숫자를 주황으로 보여줘요 (칼로리 허용 오차 5%).
const overTargetRatio = 1.05;

/// 막대가 찬 비율: 목표면 1(꽉 참), 넘어도 1이에요.
double targetFill(double value, double target) =>
    target <= 0 ? 0.0 : (value / target).clamp(0.0, 1.0);

/// 불러오기 실패 화면: 메시지와 다시 시도
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final e = toApiException(error);
    return EmptyState(
      emoji: e.isOffline ? '📦' : '💡',
      title: e.isOffline ? '인터넷 연결을 확인해 주세요' : '잠시 문제가 생겼어요',
      description: e.message,
      action: onRetry == null
          ? null
          : SizedBox(
              width: 160,
              child: OutlinedButton(
                onPressed: onRetry,
                child: const Text('다시 시도'),
              ),
            ),
    );
  }
}

/// 아래에 잠깐 알림. [actionLabel]을 주면 오른쪽에 되돌리기 같은 버튼이 붙어요.
void showSnack(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        // 버튼이 붙어도 저절로 사라지게 해요 (Flutter는 버튼이 있으면 기본으로 계속 남겨요)
        persist: false,
        duration: const Duration(seconds: 4),
        action: actionLabel == null
            ? null
            : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
      ),
    );
}

void showError(BuildContext context, Object error) =>
    showSnack(context, toApiException(error).message);

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: TossColors.orange50,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Text(
        '오프라인이에요. 마지막으로 받은 내용을 보여줘요 (읽기만 가능).',
        style: TossTextStyle.st11(color: TossColors.grey800),
      ),
    );
  }
}

/// 다이얼로그 아래 버튼 두 개 (토스식: 왼쪽 회색, 오른쪽 파랑 또는 빨강)
List<Widget> dialogActions({
  required BuildContext context,
  required String cancel,
  required String confirm,
  required VoidCallback onConfirm,
  bool danger = false,
}) {
  return [
    Row(
      children: [
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(cancel),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 52),
              backgroundColor: danger ? AppColors.danger : null,
            ),
            onPressed: onConfirm,
            child: Text(confirm),
          ),
        ),
      ],
    ),
  ];
}

/// 유료 기능·횟수 제한에 걸렸을 때: 안내하고 구독 화면으로 보내요.
Future<void> askUpgrade(
  BuildContext context,
  String message, {
  String action = '구독 알아보기',
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppEmoji('🎁', size: 40),
          const SizedBox(height: 16),
          Text(
            message,
            style: TossTextStyle.t5(
              color: AppColors.title,
              weight: TossFontWeight.semiBold,
            ),
          ),
        ],
      ),
      actions: dialogActions(
        context: ctx,
        cancel: '닫기',
        confirm: action,
        onConfirm: () {
          ctx.pop();
          context.push('/paywall');
        },
      ),
    ),
  );
}

/// 처음 불러오는 동안 보여 줘요. 서버가 잠에서 깨는 중이면(몇 초 넘게 걸리면) 기다려 달라고 알려 줘요.
class WakingLoader extends StatefulWidget {
  const WakingLoader({super.key, this.art});

  /// 든든이 같은 그림 (없으면 빙글빙글만)
  final Widget? art;

  @override
  State<WakingLoader> createState() => _WakingLoaderState();
}

class _WakingLoaderState extends State<WakingLoader> {
  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            widget.art ?? const CircularProgressIndicator(),
            const SizedBox(height: 20),
            AnimatedOpacity(
              opacity: _slow ? 1 : 0,
              duration: TossDuration.normal,
              child: Text(
                '서버를 깨우는 중이에요.\n처음 열 때는 30초쯤 걸릴 수 있어요.',
                textAlign: TextAlign.center,
                style: TossTextStyle.st11(color: AppColors.sub),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 여럿 중 하나를 고르는 둥근 칩 (고르면 파란색)
class PickChip extends StatelessWidget {
  const PickChip({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
    this.offColor = AppColors.fill,
  });

  final String label;
  final bool on;

  /// 고르지 않았을 때 바탕색 (회색 배경 위에서는 흰색)
  final Color offColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? AppColors.primary : offColor,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              label,
              style: TossTextStyle.st11(
                color: on ? Colors.white : AppColors.body,
                weight: TossFontWeight.semiBold,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
