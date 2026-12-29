import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../organizer/organizer.dart';
import 'services.dart';

/// Saves [change] to the organizer of [services] and queues a backup. If
/// saving fails, shows the generic error (unless [context] is gone, as when
/// the app locked first) and returns false.
Future<bool> updateOrganizer(
  BuildContext context,
  AppServices services,
  Organizer Function(Organizer) change,
) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final message = AppLocalizations.of(context).errorGeneric;
  return saveOrganizerChange(
    services,
    change,
    onError: () {
      if (context.mounted) {
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
    },
  );
}

/// [updateOrganizer] for a caller that may outlive its context (the editor
/// saves after its screen is gone): [onError] runs if saving fails.
Future<bool> saveOrganizerChange(
  AppServices services,
  Organizer Function(Organizer) change, {
  required void Function() onError,
}) async {
  try {
    await services.organizer.update(change);
    // Not from a listener on the store's changes: locking emits one too.
    services.scheduler.notifyChanged();
    return true;
  } catch (_) {
    onError();
    return false;
  }
}
