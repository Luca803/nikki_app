import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;

import 'l10n/app_localizations.dart';
import 'ui/auto_lock.dart';
import 'ui/preferences.dart';
import 'ui/screens/album_screen.dart';
import 'ui/screens/albums_screen.dart';
import 'ui/screens/favorites_screen.dart';
import 'ui/screens/finish_restore_screen.dart';
import 'ui/screens/home_shell.dart';
import 'ui/screens/lock_screen.dart';
import 'ui/screens/my_tags_screen.dart';
import 'ui/screens/note_editor_screen.dart';
import 'ui/screens/recover_screen.dart';
import 'ui/screens/restore_screen.dart';
import 'ui/screens/settings_screen.dart';
import 'ui/screens/setup_screen.dart';
import 'ui/screens/stats_screen.dart';
import 'ui/screens/timeline_screen.dart';
import 'ui/screens/welcome_screen.dart';
import 'ui/services.dart';
import 'ui/theme.dart';

const _onboardingRoutes = {'/welcome', '/setup', '/restore'};
const _lockRoutes = {'/lock', '/lock/recover'};
const finishRestoreRoute = '/finish-restore';

/// Where [state] allows [location] to stay, or the location to send it to.
/// An unlocked diary with a [RestoreStatus.pending] restore goes to
/// [finishRestoreRoute].
String? lockRedirect(
  LockState state,
  String location, {
  RestoreStatus restore = RestoreStatus.none,
}) => switch (state) {
  LockState.noVault => _onboardingRoutes.contains(location) ? null : '/welcome',
  LockState.locked => _lockRoutes.contains(location) ? null : '/lock',
  LockState.unlocked when restore == RestoreStatus.pending =>
    location == finishRestoreRoute ? null : finishRestoreRoute,
  LockState.unlocked =>
    _onboardingRoutes.contains(location) || _lockRoutes.contains(location)
        ? '/'
        : null,
};

/// The app router. Redirects follow [lockProvider] in [container].
GoRouter buildRouter(
  ProviderContainer container, {
  String initialLocation = '/',
}) {
  // Lives as long as the container; disposing the container closes the
  // subscription.
  final refresh = ValueNotifier<int>(0);
  container
    ..listen<LockState>(lockProvider, (_, _) => refresh.value++)
    ..listen<RestoreStatus>(restoreStatusProvider, (_, _) => refresh.value++);
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: refresh,
    redirect: (context, state) => lockRedirect(
      container.read(lockProvider),
      state.matchedLocation,
      restore: container.read(restoreStatusProvider),
    ),
    routes: [
      // The tab screens, each keeping its own state, under the bottom bar.
      // Every other route is outside the shell and covers the bar.
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const TimelineScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/albums',
                builder: (_, _) => const AlbumsScreen(),
                routes: [
                  GoRoute(
                    path: 'favorites',
                    builder: (_, _) => const FavoritesScreen(),
                  ),
                  GoRoute(
                    path: ':albumId',
                    builder: (_, state) =>
                        AlbumScreen(albumId: state.pathParameters['albumId']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/stats', builder: (_, _) => const StatsScreen()),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/note/:id',
        builder: (_, state) => NoteEditorScreen(
          id: state.pathParameters['id']!,
          albumId: state.uri.queryParameters['album'],
        ),
      ),
      GoRoute(
        path: '/settings',
        builder: (_, _) => const SettingsScreen(),
        routes: [
          GoRoute(path: 'tags', builder: (_, _) => const MyTagsScreen()),
        ],
      ),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/setup', builder: (_, _) => const SetupScreen()),
      GoRoute(path: '/restore', builder: (_, _) => const RestoreScreen()),
      GoRoute(
        path: finishRestoreRoute,
        builder: (_, _) => const FinishRestoreScreen(),
      ),
      GoRoute(
        path: '/lock',
        builder: (_, _) => const LockScreen(),
        routes: [
          GoRoute(path: 'recover', builder: (_, _) => const RecoverScreen()),
        ],
      ),
    ],
  );
}

/// Root widget: dark theme only, router-driven.
class NikkiApp extends StatelessWidget {
  const NikkiApp({
    super.key,
    required this.container,
    required this.router,
    this.now = DateTime.now,
  });

  final ProviderContainer container;
  final GoRouter router;

  /// The clock for [AutoLock].
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) => UncontrolledProviderScope(
    container: container,
    child: Consumer(
      builder: (context, ref, _) => MaterialApp.router(
        title: 'Nikki',
        debugShowCheckedModeBanner: false,
        theme: buildDarkTheme(),
        darkTheme: buildDarkTheme(),
        themeMode: ThemeMode.dark,
        locale: appLocale(
          ref.watch(displayPrefsProvider.select((p) => p.language)),
        ),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: supportedAppLocales,
        routerConfig: router,
        builder: (context, child) =>
            AutoLock(now: now, child: child ?? const SizedBox.shrink()),
      ),
    ),
  );
}

/// The app's strings plus material_ui's own Material localizations (not
/// flutter_localizations', which `AppLocalizations.localizationsDelegates`
/// would bring).
const appLocalizationsDelegates = [
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

/// The UI languages. With no match for the device language, Flutter picks
/// the first: English.
const supportedAppLocales = [Locale('en'), Locale('it')];

/// The locale for [language]; null follows the device.
Locale? appLocale(AppLanguage language) => switch (language) {
  AppLanguage.system => null,
  AppLanguage.italian => const Locale('it'),
  AppLanguage.english => const Locale('en'),
};
