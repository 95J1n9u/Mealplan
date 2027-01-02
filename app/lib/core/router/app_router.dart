import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/consent_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/cook/cook_detail_screen.dart';
import '../../features/cook/cook_screen.dart';
import '../../features/diary/diary_photo_screen.dart';
import '../../features/home/home_shell.dart';
import '../../features/intro/intro_screen.dart';
import '../../features/plan/meal_detail_screen.dart';
import '../../features/plan/meal_edit_screen.dart';
import '../../features/plan/plan_create_screen.dart';
import '../../features/plan/plan_screen.dart';
import '../../features/plans/saved_plans_screen.dart';
import '../../features/profile/goal_screen.dart';
import '../../features/settings/feedback_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/fridge/fridge_screen.dart';
import '../../features/fridge/pantry_screen.dart';
import '../../features/coach/coach_screen.dart';
import '../../features/community/admin_reports_screen.dart';
import '../../features/community/community_screen.dart';
import '../../features/community/post_screen.dart';
import '../../features/community/post_write_screen.dart';
import '../../features/report/weekly_report_screen.dart';
import '../../features/roulette/roulette_screen.dart';
import '../../features/subscription/paywall_screen.dart';
import '../../features/taste/taste_screen.dart';
import '../../features/weight/weight_screen.dart';
import '../auth/session.dart';
import '../models/community.dart';
import '../models/models.dart';

/// 단계마다 갈 수 있는 첫 화면
String? gate(SessionPhase phase, String loc) {
  switch (phase) {
    case SessionPhase.loading:
      return loc == '/splash' ? null : '/splash';
    case SessionPhase.intro:
      return loc == '/intro' ? null : '/intro';
    case SessionPhase.loggedOut:
      return loc == '/login' ? null : '/login';
    case SessionPhase.needsConsent:
      return loc == '/consent' ? null : '/consent';
    case SessionPhase.needsProfile:
      return loc == '/goal' ? null : '/goal';
    case SessionPhase.needsTaste:
      return loc == '/taste' ? null : '/taste?first=1';
    case SessionPhase.ready:
      const setup = {'/splash', '/intro', '/login', '/consent'};
      return setup.contains(loc) ? '/plan' : null;
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final listenable = SessionListenable(ref);
  ref.onDispose(listenable.dispose);
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: listenable,
    redirect: (context, state) =>
        gate(ref.read(sessionProvider), state.matchedLocation),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const _Splash()),
      GoRoute(path: '/intro', builder: (_, _) => const IntroScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/consent', builder: (_, _) => const ConsentScreen()),
      GoRoute(
        path: '/goal',
        builder: (_, state) => GoalScreen(
          editing: state.uri.queryParameters['edit'] == '1',
          weightKg: double.tryParse(state.uri.queryParameters['weight'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/create',
        builder: (_, state) =>
            PlanCreateScreen(quick: state.uri.queryParameters['quick'] == '1'),
      ),
      GoRoute(path: '/paywall', builder: (_, _) => const PaywallScreen()),
      GoRoute(
        path: '/taste',
        builder: (_, state) =>
            TasteScreen(first: state.uri.queryParameters['first'] == '1'),
      ),
      GoRoute(
        path: '/meal/:mealId',
        builder: (_, state) => MealDetailScreen(
          mealId: int.parse(state.pathParameters['mealId']!),
        ),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (_, state) => MealEditScreen(
              mealId: int.parse(state.pathParameters['mealId']!),
              eatOut: state.uri.queryParameters['out'] == '1',
              picked: state.extra is EatenOption
                  ? state.extra as EatenOption
                  : null,
            ),
          ),
        ],
      ),
      GoRoute(path: '/history', builder: (_, _) => const SavedPlansScreen()),
      GoRoute(path: '/pantry', builder: (_, _) => const PantryScreen()),
      GoRoute(path: '/feedback', builder: (_, _) => const FeedbackScreen()),
      GoRoute(path: '/roulette', builder: (_, _) => const RouletteScreen()),
      GoRoute(path: '/weight', builder: (_, _) => const WeightScreen()),
      GoRoute(path: '/report', builder: (_, _) => const WeeklyReportScreen()),
      GoRoute(
        path: '/diary/:id',
        builder: (_, state) =>
            DiaryPhotoScreen(id: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(path: '/coach', builder: (_, _) => const CoachScreen()),
      // extra: 새 글이면 처음 고를 종류(PostKind), 고치기면 그 글(Post)
      GoRoute(
        path: '/community/write',
        builder: (_, state) => PostWriteScreen(
          kind: state.extra is PostKind ? state.extra as PostKind : null,
          edit: state.extra is Post ? state.extra as Post : null,
        ),
      ),
      GoRoute(
        path: '/community/admin',
        builder: (_, _) => const AdminReportsScreen(),
      ),
      GoRoute(
        path: '/community/:id',
        builder: (_, state) =>
            PostScreen(id: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/cook/:dishId',
        builder: (_, state) => CookDetailScreen(
          dishId: int.parse(state.pathParameters['dishId']!),
          item: state.extra is PlanItem ? state.extra as PlanItem : null,
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/plan', builder: (_, _) => const PlanScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/cook', builder: (_, _) => const CookScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/diary', builder: (_, _) => const DiaryTab()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/shopping',
                builder: (_, _) => const KitchenScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, _) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
