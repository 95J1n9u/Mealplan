import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/time/clock.dart';
import '../../core/ui/blue_header.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import '../community/community_state.dart';
import '../plan/meal_photos.dart';
import '../plan/plan_state.dart';
import 'photo_add.dart';

/// "기록" 탭: 먹은 음식 사진을 바둑판으로 모아 봐요. 사진은 이 휴대폰에만 있어요.
/// 사진은 식단표의 끼니 카드에서 넣어요. 오늘 식단이 없을 때만 여기서 바로 찍어요.
class DiaryScreen extends ConsumerWidget {
  const DiaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final diary = ref.watch(mealDiaryProvider);
    final now = ref.watch(clockProvider)();
    final photos = diary.value ?? const <MealPhoto>[];
    final planned =
        ref
            .watch(currentPlanProvider)
            .value
            ?.plan
            .days
            .any((d) => DateUtils.isSameDay(d.date, now)) ??
        false;
    void add() => planned ? context.go('/plan') : addMealPhoto(context, ref);
    final header = BlueHeader(
      title: '식단 기록',
      actions: [
        if (!planned)
          HeaderIconButton(
            icon: Icons.add_a_photo_outlined,
            tooltip: '사진 넣기',
            onPressed: add,
          ),
      ],
      children: [
        const DiarySwitch(),
        const SizedBox(height: 4),
        HeaderTiles(
          tiles: [
            HeaderTile(
              label: '이번 달 사진',
              value:
                  '${photos.where((p) => p.date.year == now.year && p.date.month == now.month).length}장',
            ),
            HeaderTile(label: '사진 이어서', value: '${photoStreak(photos, now)}일'),
            HeaderTile(label: '모은 사진', value: '${photos.length}장'),
          ],
        ),
      ],
    );
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: switch (diary) {
        AsyncError(:final error) => Column(
          children: [
            header,
            Expanded(
              child: ErrorView(
                error: error,
                onRetry: () => ref.invalidate(mealDiaryProvider),
              ),
            ),
          ],
        ),
        AsyncData() when photos.isEmpty => Column(
          children: [
            header,
            Expanded(
              child: EmptyState(
                art: const Mascot(mood: MascotMood.cheer, size: 110),
                title: '먹은 음식을 찍어 모아요',
                description: wrapByWords(
                  '식단표에서 끼니마다 사진을 넣으면 여기에 모여요. 인스타그램에 올릴 그림도 만들어 드려요.',
                ),
                action: FilledButton.icon(
                  onPressed: add,
                  icon: const Icon(Icons.photo_camera_outlined, size: 20),
                  label: Text(planned ? '식단표에서 사진 넣기' : '첫 사진 넣기'),
                ),
              ),
            ),
          ],
        ),
        AsyncData() => CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: header),
            for (final (month, list) in _months(photos)) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                  child: Text(
                    month.year == now.year
                        ? '${month.month}월'
                        : '${month.year}년 ${month.month}월',
                    style: TossTextStyle.t5(
                      color: AppColors.title,
                      weight: TossFontWeight.bold,
                    ),
                  ),
                ),
              ),
              SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 2,
                  crossAxisSpacing: 2,
                  childAspectRatio: 0.8,
                ),
                itemCount: list.length,
                itemBuilder: (_, i) => _Cell(photo: list[i]),
              ),
            ],
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                child: Text(
                  wrapByWords(
                    '식단표에서 넣은 사진이 여기에 모여요. 사진은 이 휴대폰에만 있어요. 앱을 지우거나 휴대폰을 바꾸면 사라지니, 남기고 싶은 사진은 공유로 저장해 주세요.',
                  ),
                  textAlign: TextAlign.center,
                  style: TossTextStyle.st13(color: AppColors.hint),
                ),
              ),
            ),
          ],
        ),
        _ => Column(
          children: [
            header,
            const Expanded(child: Center(child: CircularProgressIndicator())),
          ],
        ),
      },
    );
  }

  /// 달마다 묶어요 (받은 순서 그대로: 최근 것부터)
  static List<(DateTime, List<MealPhoto>)> _months(List<MealPhoto> photos) {
    final out = <DateTime, List<MealPhoto>>{};
    for (final p in photos) {
      (out[DateTime(p.date.year, p.date.month)] ??= []).add(p);
    }
    return [for (final e in out.entries) (e.key, e.value)];
  }
}

/// 파란 머리 안 [내 기록 | 이야기] 스위치
class DiarySwitch extends ConsumerWidget {
  const DiarySwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => HeaderSwitch(
    labels: const ['내 기록', '이야기'],
    index: ref.watch(diaryTalkProvider) ? 1 : 0,
    onPick: (i) => ref.read(diaryTalkProvider.notifier).show(i == 1),
  );
}

class _Cell extends StatelessWidget {
  const _Cell({required this.photo});

  final MealPhoto photo;

  @override
  Widget build(BuildContext context) {
    final title = '${photo.date.day}일 ${photo.label}';
    return Semantics(
      button: true,
      label: '$title 사진',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => context.push('/diary/${photo.id}'),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppColors.fill),
            Image.file(File(photo.path), fit: BoxFit.cover, cacheWidth: 400),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black54],
                  ),
                ),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TossTextStyle.st13(
                    color: Colors.white,
                    weight: TossFontWeight.semiBold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
