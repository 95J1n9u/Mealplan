import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/ui/theme.dart';

class MealPlanApp extends ConsumerWidget {
  const MealPlanApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: '든든한끼',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
