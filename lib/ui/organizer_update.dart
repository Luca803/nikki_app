import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../organizer/organizer.dart';
import '../organizer/organizer_store.dart';

/// Saves [change] to [store]. If that fails, shows the generic error (unless
/// [context] is gone, as when the app locked first) and returns false.
Future<bool> updateOrganizer(
  BuildContext context,
  OrganizerStore store,
  Organizer Function(Organizer) change,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final message = AppLocalizations.of(context).errorGeneric;
  try {
    await store.update(change);
    return true;
  } catch (_) {
    if (context.mounted) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
    return false;
  }
}
