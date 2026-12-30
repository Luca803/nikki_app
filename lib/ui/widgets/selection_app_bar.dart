import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// The app bar of selection mode: a close button, how many items are
/// selected, and what can be done with them.
class SelectionAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SelectionAppBar({
    super.key,
    required this.count,
    required this.onClose,
    required this.actions,
  });

  final int count;
  final VoidCallback onClose;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) => AppBar(
    leading: IconButton(
      tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
      icon: const Icon(Icons.close),
      onPressed: onClose,
    ),
    // Shrinks rather than being cut off next to the actions.
    title: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(AppLocalizations.of(context).selectedCount(count)),
    ),
    actions: actions,
  );
}
