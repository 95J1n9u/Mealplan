import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'cook_screen.dart';

/// 메뉴 요리 영상: 처음엔 썸네일, 누르면 그 자리에서 유튜브 플레이어로 재생해요.
/// 영상이 없으면 만드는 순서 글을, 글도 없으면 '준비 중' 자리를 보여줘요.
/// 아래에 "영상이 이상해요" 신고가 있어요.
class DishVideoBox extends ConsumerWidget {
  const DishVideoBox({
    super.key,
    required this.dishId,
    this.allSteps = false,
    this.videoOnly = false,
  });

  final int dishId;

  /// 순서 글을 다 보여줄지. 아니면 앞의 몇 줄만 (요리 탭)
  final bool allSteps;

  /// 영상만 보여줘요. 영상이 없으면 아무것도 안 그려요 (메뉴 화면은 순서 글을 따로 보여줘요)
  final bool videoOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(dishDetailProvider(dishId)).value;
    final video = detail?.video;
    if (video == null) {
      if (videoOnly) return const SizedBox.shrink();
      final steps = detail?.steps ?? const <String>[];
      if (steps.isEmpty) return const VideoPlaceholder();
      return RecipeSteps(steps: steps, max: allSteps ? null : 3);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _VideoPlayerBox(key: ValueKey(video.youtubeId), video: video),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                video.channel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TossTextStyle.st12(color: AppColors.sub),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.sub,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: () => _report(context, ref),
              child: Text(
                '영상이 이상해요',
                style: TossTextStyle.st12(color: AppColors.sub),
              ),
            ),
          ],
        ),
        Text(
          wrapByWords('영상은 참고용이에요. 재료와 양은 앱의 레시피와 다를 수 있어요.'),
          style: TossTextStyle.st11(color: AppColors.hint),
        ),
      ],
    );
  }

  Future<void> _report(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('다른 영상으로 바꿀까요?'),
        content: const Text('메뉴와 맞지 않거나 볼 수 없는 영상이면 알려 주세요. 다른 영상을 찾아 둘게요.'),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: dialogActions(
          context: context,
          cancel: '취소',
          confirm: '바꿔 주세요',
          onConfirm: () => Navigator.pop(context, true),
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(repositoryProvider).reportVideo(dishId);
      ref.invalidate(dishDetailProvider(dishId));
      if (context.mounted) showSnack(context, '알려 주셔서 고마워요. 다른 영상을 찾아 둘게요');
    } catch (_) {
      if (context.mounted) showSnack(context, '지금은 알릴 수 없어요. 잠시 뒤 다시 해 주세요');
    }
  }
}

class _VideoPlayerBox extends StatefulWidget {
  const _VideoPlayerBox({super.key, required this.video});

  final DishVideo video;

  @override
  State<_VideoPlayerBox> createState() => _VideoPlayerBoxState();
}

class _VideoPlayerBoxState extends State<_VideoPlayerBox> {
  YoutubePlayerController? _controller;

  void _play() {
    setState(() {
      _controller = YoutubePlayerController.fromVideoId(
        videoId: widget.video.youtubeId,
        autoPlay: true,
        params: const YoutubePlayerParams(
          showFullscreenButton: true,
          strictRelatedVideos: true,
        ),
      );
    });
  }

  @override
  void dispose() {
    _controller?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: c != null
            ? YoutubePlayer(controller: c, aspectRatio: 16 / 9)
            : _Thumbnail(video: widget.video, onTap: _play),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.video, required this.onTap});

  final DishVideo video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '요리 영상 보기: ${video.title}',
      child: GestureDetector(
        onTap: onTap,
        onLongPress: () => launchUrl(
          Uri.parse(video.watchUrl),
          mode: LaunchMode.externalApplication,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              video.thumbnailUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: TossColors.grey200),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0x8C000000)],
                ),
              ),
            ),
            const Center(
              child: CircleAvatar(
                radius: 26,
                backgroundColor: Color(0xE6FFFFFF),
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 34,
                  color: TossColors.grey900,
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: Text(
                video.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TossTextStyle.st12(
                  color: const Color(0xFFFFFFFF),
                  weight: TossFontWeight.semiBold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 만드는 순서 글. 번호를 붙여 한 줄씩 보여줘요
class RecipeSteps extends StatelessWidget {
  const RecipeSteps({super.key, required this.steps, this.max});

  final List<String> steps;

  /// 이만큼만 보여주고 나머지는 '메뉴를 눌러 보세요'로 줄여요 (null이면 전부)
  final int? max;

  @override
  Widget build(BuildContext context) {
    final shown = max == null ? steps : steps.take(max!).toList();
    final rest = steps.length - shown.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '만드는 순서',
            style: TossTextStyle.st12(
              color: AppColors.title,
              weight: TossFontWeight.semiBold,
            ),
          ),
          for (final (i, step) in shown.indexed) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 20,
                  child: Text(
                    '${i + 1}',
                    style: TossTextStyle.st12(
                      color: AppColors.primary,
                      weight: TossFontWeight.bold,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    wrapByWords(step),
                    style: TossTextStyle.st12(color: AppColors.body),
                  ),
                ),
              ],
            ),
          ],
          if (rest > 0) ...[
            const SizedBox(height: 8),
            Text(
              '나머지 $rest단계는 메뉴를 눌러 볼 수 있어요',
              style: TossTextStyle.st11(color: AppColors.sub),
            ),
          ],
        ],
      ),
    );
  }
}
