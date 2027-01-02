import 'package:go_router/go_router.dart';

import '../../core/ads/banner_ad.dart';

import 'package:material_ui/material_ui.dart';

/// 아래 탭: 식단표, 요리, 기록(먹은 음식 사진), 냉장고·장보기, 설정 (지난 식단은 설정 안에)
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BottomBanner(),
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.1,
            child: NavigationBar(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: (i) =>
                  shell.goBranch(i, initialLocation: i == shell.currentIndex),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.restaurant_menu_outlined),
                  selectedIcon: Icon(Icons.restaurant_menu),
                  label: '식단표',
                ),
                NavigationDestination(
                  icon: Icon(Icons.soup_kitchen_outlined),
                  selectedIcon: Icon(Icons.soup_kitchen),
                  label: '요리',
                ),
                NavigationDestination(
                  icon: Icon(Icons.photo_library_outlined),
                  selectedIcon: Icon(Icons.photo_library),
                  label: '기록·이야기',
                ),
                NavigationDestination(
                  icon: Icon(Icons.kitchen_outlined),
                  selectedIcon: Icon(Icons.kitchen),
                  label: '냉장고·장보기',
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings),
                  label: '설정',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
