import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../organizer/organizer.dart';
import '../theme_names.dart';
import 'utf16_length_limit.dart';

/// Asks for the name of a new personal tag, or a new one for [initial].
/// Returns it trimmed and valid for [organizer], or null when cancelled.
Future<String?> showTagNameDialog(
  BuildContext context, {
  required Organizer organizer,
  PersonalTag? initial,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TagNameDialog(organizer: organizer, initial: initial),
);

/// Why [name] (trimmed, not empty) cannot be the name of a personal tag, or
/// null if it can. A theme's name in either language is taken.
String? _clash(
  AppLocalizations l,
  Organizer organizer,
  String name,
  String? exceptId,
) {
  final lower = name.toLowerCase();
  for (final locale in AppLocalizations.supportedLocales) {
    final strings = lookupAppLocalizations(locale);
    for (final theme in ThemeTag.values) {
      if (themeDisplayName(strings, theme).toLowerCase() == lower) {
        return l.tagNameIsTheme;
      }
    }
  }
  final taken = organizer.personalTags.any(
    (t) => t.id != exceptId && t.name.toLowerCase() == lower,
  );
  return taken ? l.tagNameTaken : null;
}

class _TagNameDialog extends StatefulWidget {
  const _TagNameDialog({required this.organizer, this.initial});

  final Organizer organizer;
  final PersonalTag? initial;

  @override
  State<_TagNameDialog> createState() => _TagNameDialogState();
}

class _TagNameDialogState extends State<_TagNameDialog> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '')
    ..addListener(() => setState(() {}));

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final name = _name.text.trim();
    final error = name.isEmpty
        ? null
        : _clash(l, widget.organizer, name, widget.initial?.id);
    final canSave = name.isNotEmpty && error == null;
    void save() {
      if (canSave) Navigator.of(context).pop(name);
    }

    return AlertDialog(
      title: Text(widget.initial == null ? l.newTag : l.editTag),
      scrollable: true,
      content: TextField(
        key: const ValueKey('tag-name'),
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [Utf16LengthLimit(personalTagNameMaxLength)],
        decoration: InputDecoration(
          labelText: l.tagName,
          counterText: '${_name.text.length}/$personalTagNameMaxLength',
          errorText: error,
          // Room for the reason at large text sizes.
          errorMaxLines: 8,
        ),
        // Keeps the keyboard up when the name cannot be saved.
        onEditingComplete: save,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        TextButton(onPressed: canSave ? save : null, child: Text(l.save)),
      ],
    );
  }
}
