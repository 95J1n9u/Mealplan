import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

final weeklyReportProvider = FutureProvider.autoDispose<WeeklyReport>(
  (ref) => ref.read(repositoryProvider).weeklyReport(),
);

/// 주간 리포트와 코치 한마디 (구독). 기록한 끼니만 세고, 평균은 끼니를 다 기록한 날로 내요.
class WeeklyReportScreen extends ConsumerWidget {
  const WeeklyReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(weeklyReportProvider);
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('주간 리포트'),
      ),
      body: switch (r) {
        AsyncData(:final value) => _body(context, value),
        AsyncError(:final error) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(weeklyReportProvider),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _stat(String label, String value, [String? sub]) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TossTextStyle.st11(color: AppColors.sub)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TossTextStyle.t4(
            color: AppColors.title,
            weight: TossFontWeight.bold,
          ),
        ),
        if (sub != null)
          Text(sub, style: TossTextStyle.st12(color: AppColors.hint)),
      ],
    ),
  );

  Widget _body(BuildContext context, WeeklyReport r) {
    if (r.days == 0) {
      return const EmptyState(
        art: Mascot(mood: MascotMood.basic, size: 110),
        title: '아직 리포트가 없어요',
        description: '식단을 만들고 하루가 지나면 리포트가 생겨요.',
      );
    }
    return ListView(
      padding: EdgeInsets.only(bottom: bottomGap(context)),
      children: [
        PageTitle(
          '지난 ${r.days}일',
          description: wrapByWords(
            r.recordedMeals == 0
                ? '아직 기록한 끼니가 없어요. 먹은 끼니를 체크하면 여기에 모여요.'
                : r.recordedDays == 0
                ? '하루 끼니를 다 기록한 날부터 평균을 보여 드려요.'
                : '기록한 끼니만 세요. 평균은 끼니를 다 기록한 ${r.recordedDays}일로 냈어요.',
          ),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        ),
        SectionCard(
          child: Column(
            children: [
              Row(
                children: [
                  _stat(
                    '단백질 하루 평균',
                    r.recordedDays == 0 ? '-' : '${fmt(r.avgProtein)}g',
                    '목표 ${fmt(r.targetProtein)}g',
                  ),
                  _stat(
                    '열량 하루 평균',
                    r.recordedDays == 0 ? '-' : '${fmt(r.avgKcal)}kcal',
                    '목표 ${fmt(r.targetKcal)}kcal',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _stat('단백질 채운 날', '${r.proteinDays}/${r.days}일'),
                  _stat(
                    '직접 기록한 끼니',
                    '${r.recordedMeals}/${r.totalMeals}끼',
                    r.skippedMeals > 0 ? '거른 끼니 ${r.skippedMeals}번' : null,
                  ),
                ],
              ),
            ],
          ),
        ),
        SectionCard(
          title: '코치 한마디',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final t in r.tips)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2, right: 8),
                        child: Mascot(mood: MascotMood.cheer, size: 24),
                      ),
                      Expanded(
                        child: Text(
                          wrapByWords(t),
                          style: TossTextStyle.t6(color: AppColors.body),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
