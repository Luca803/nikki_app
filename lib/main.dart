import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'backup/background.dart';
import 'ui/export_flow.dart';
import 'ui/preferences.dart';
import 'ui/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Day names and months in the device language (see ui/dates.dart).
  await initializeDateFormatting();
  final services = await AppServices.production();
  // Loaded before the first frame so the language is right from the start.
  final prefs = await loadDisplayPrefs(services.secrets);
  final container = ProviderContainer(
    overrides: [
      appServicesProvider.overrideWithValue(services),
      initialDisplayPrefsProvider.overrideWithValue(prefs),
    ],
  );
  await container.read(lockProvider.notifier).refresh();

  // Initializes Workmanager with backupCallbackDispatcher and drops the
  // periodic job of earlier versions. Never throws.
  await initBackgroundBackup();

  // Each change: a backup 10 s later and a queued job for when the app is
  // closed or offline (see BackupScheduler).
  services.notes.changes.listen((_) => services.scheduler.notifyChanged());
  if (await services.vault.exists()) {
    // Connects only if something is pending. Never throws; notConfigured
    // and failures are recorded in the state.
    unawaited(services.scheduler.runIfPending());
  }

  // Plaintext export copies left by the file dialog; never blocks startup.
  unawaited(
    getTemporaryDirectory().then(deleteStaleExports).catchError((Object _) {}),
  );

  runApp(NikkiApp(container: container, router: buildRouter(container)));
}
