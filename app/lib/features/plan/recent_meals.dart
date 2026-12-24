import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

/// 최근에 먹은 끼니 (끼니 이름별). 못 받으면 없는 걸로 봐요. 기록은 검색으로도 할 수 있어요.
final recentMealsProvider = FutureProvider.autoDispose
    .family<List<RecentMeal>, String>((ref, label) async {
      try {
        return await ref.read(repositoryProvider).recentEaten(label);
      } catch (_) {
        return const [];
      }
    });

/// 최근에 먹은 끼니 줄들: 메뉴 이름과 열량. 누르면 [onTap].
class RecentMealList extends StatelessWidget {
  const RecentMealList({super.key, required this.meals, this.onTap});

  final List<RecentMeal> meals;
  final ValueChanged<RecentMeal>? onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in meals)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Material(
              color: AppColors.page,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onTap == null ? null : () => onTap!(m),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          m.names,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TossTextStyle.t6(color: AppColors.title),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${fmt(m.kcal)}kcal',
                        style: TossTextStyle.st12(color: AppColors.sub),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
