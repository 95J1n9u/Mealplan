import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/models/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'cook_screen.dart';
import 'cook_steps.dart';
import 'dish_video.dart';
import 'kitchen_amount.dart';

/// 요리 상세: 요리 영상(유튜브), 조리 시간·난이도·단백질·열량, 오늘 먹을 양에 맞춘 재료 체크리스트
/// (부엌 단위와 그램), 누르면 한 단계씩 지워지는 만드는 순서. 보는 동안 화면이 꺼지지 않아요.
class CookDetailScreen extends ConsumerStatefulWidget {
  const CookDetailScreen({super.key, required this.dishId, this.item});

  final int dishId;

  /// 식단에서 들어왔으면 그 끼니의 메뉴 (먹을 양으로 재료를 맞춰요)
  final PlanItem? item;

  @override
  ConsumerState<CookDetailScreen> createState() => _CookDetailScreenState();
}

class _CookDetailScreenState extends ConsumerState<CookDetailScreen> {
  final _have = <String>{};

  @override
  void initState() {
    super.initState();
    // 요리하는 동안 화면이 꺼지지 않게 해요 (못 켜도 화면은 그대로 써요)
    unawaited(WakelockPlus.enable().catchError((_) {}));
  }

  @override
  void dispose() {
    unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(dishDetailProvider(widget.dishId));
    final item = widget.item;
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: Text(item?.name ?? detail.value?.dish.name ?? '요리'),
      ),
      body: switch (detail) {
        AsyncData(:final value) => _body(value, item),
        AsyncError(:final error) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(dishDetailProvider(widget.dishId)),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _body(DishDetail d, PlanItem? item) {
    final portion = item?.portion ?? 1.0;
    final n = item?.nutrition ?? d.dish.perServing;
    final ingredients = [
      for (final i in d.ingredients)
        if (i.name != '물') i,
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(0, 4, 0, bottomGap(context)),
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (d.video != null) ...[
                DishVideoBox(dishId: widget.dishId, videoOnly: true),
                const SizedBox(height: 14),
              ],
              Text(
                item?.amountLabel == null
                    ? '1인분'
                    : '오늘 먹을 양 · ${item!.amountLabel}',
                style: TossTextStyle.st11(color: AppColors.sub),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (d.prepMinutes case final m?) CookChip('$m분'),
                  CookChip(d.effortKo),
                  CookChip('단백질 ${fmt(n.proteinG)}g'),
                  CookChip('${fmt(n.kcal)}kcal'),
                ],
              ),
            ],
          ),
        ),
        SectionCard(
          title: '재료',
          trailing: Text(
            '${_have.length}/${ingredients.length} 준비',
            style: TossTextStyle.st11(color: AppColors.sub),
          ),
          padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
          child: Column(
            children: [
              for (final i in ingredients)
                CheckboxListTile(
                  value: _have.contains(i.name),
                  onChanged: (v) => setState(
                    () => v == true ? _have.add(i.name) : _have.remove(i.name),
                  ),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  title: Text(
                    i.name,
                    style: TossTextStyle.t6(
                      color: _have.contains(i.name)
                          ? AppColors.hint
                          : AppColors.body,
                    ),
                  ),
                  secondary: _Amount(
                    grams: i.grams * portion,
                    unit: i.unit,
                    unitG: i.unitG,
                  ),
                ),
            ],
          ),
        ),
        if (d.allergens.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              '알레르기: ${d.allergens.map((a) => allergenNames[a] ?? a).join(', ')}',
              style: TossTextStyle.st12(color: AppColors.sub),
            ),
          ),
        if (d.steps.isNotEmpty)
          CookSteps(steps: d.steps)
        else if (d.video == null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: NoticeBox(
              '만드는 법 영상과 순서는 메뉴마다 채우고 있어요. 그동안은 재료와 양을 먼저 챙겨 주세요.',
            ),
          ),
      ],
    );
  }
}

/// 재료 양: 부엌 단위(간장 1큰술)를 먼저, 그램은 옆에 작게
class _Amount extends StatelessWidget {
  const _Amount({required this.grams, this.unit, this.unitG});

  final double grams;
  final String? unit;
  final double? unitG;

  @override
  Widget build(BuildContext context) {
    final kitchen = kitchenAmount(grams, unit, unitG);
    // 10g보다 적으면 소수 한 자리 (5.0g은 5g으로)
    final rounded = grams >= 10
        ? '${grams.round()}'
        : grams.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    final g = '${rounded}g';
    return Text.rich(
      TextSpan(
        children: [
          if (kitchen != null)
            TextSpan(
              text: '$kitchen  ',
              style: TossTextStyle.t6(color: AppColors.body),
            ),
          TextSpan(
            text: g,
            style: TossTextStyle.st11(color: AppColors.sub),
          ),
        ],
      ),
    );
  }
}
