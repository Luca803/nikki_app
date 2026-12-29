import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// The tab screens with the bottom navigation bar.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // Back on the root of another tab returns to the diary instead of
    // leaving the app.
    return PopScope(
      canPop: navigationShell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) navigationShell.goBranch(0);
      },
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          // Tapping the current tab returns it to its root.
          onDestinationSelected: (i) => navigationShell.goBranch(
            i,
            initialLocation: i == navigationShell.currentIndex,
          ),
          destinations: [
            NavigationDestination(
              key: const ValueKey('nav-diary'),
              icon: const Icon(Icons.book_outlined),
              selectedIcon: const Icon(Icons.book),
              label: l.navDiary,
            ),
            NavigationDestination(
              key: const ValueKey('nav-albums'),
              icon: const Icon(Icons.photo_album_outlined),
              selectedIcon: const Icon(Icons.photo_album),
              label: l.navAlbums,
            ),
            NavigationDestination(
              key: const ValueKey('nav-stats'),
              icon: const Icon(Icons.insights_outlined),
              selectedIcon: const Icon(Icons.insights),
              label: l.navStats,
            ),
          ],
        ),
      ),
    );
  }
}
