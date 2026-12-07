import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'editing_ops.dart';

/// Markdown formatting buttons for [controller]: they wrap the selection or
/// toggle the prefix of the selected lines. Meant to sit just above the
/// keyboard; tapping it does not take the focus from the text field.
class FormatToolbar extends StatelessWidget {
  const FormatToolbar({super.key, required this.controller});

  final TextEditingController controller;

  void _apply(TextEditingValue Function(TextEditingValue) op) {
    controller.value = op(controller.value);
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    final l = AppLocalizations.of(context);
    Widget button(
      String label,
      Widget icon,
      TextEditingValue Function(TextEditingValue) op,
    ) => IconButton(
      tooltip: label,
      icon: icon,
      color: color,
      onPressed: () => _apply(op),
    );

    Widget heading(String text) => Text(
      text,
      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: color),
    );

    return TextFieldTapRegion(
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              button(
                l.formatHeading1,
                heading('H1'),
                (v) => toggleLinePrefix(v, LinePrefix.heading1),
              ),
              button(
                l.formatHeading2,
                heading('H2'),
                (v) => toggleLinePrefix(v, LinePrefix.heading2),
              ),
              button(
                l.formatBold,
                const Icon(Icons.format_bold),
                (v) => toggleInline(v, '**'),
              ),
              button(
                l.formatItalic,
                const Icon(Icons.format_italic),
                (v) => toggleInline(v, '*'),
              ),
              button(
                l.formatStrikethrough,
                const Icon(Icons.format_strikethrough),
                (v) => toggleInline(v, '~~'),
              ),
              button(
                l.formatBulletedList,
                const Icon(Icons.format_list_bulleted),
                (v) => toggleLinePrefix(v, LinePrefix.bullet),
              ),
              button(
                l.formatNumberedList,
                const Icon(Icons.format_list_numbered),
                (v) => toggleLinePrefix(v, LinePrefix.numbered),
              ),
              button(
                l.formatCheckbox,
                const Icon(Icons.check_box_outlined),
                (v) => toggleLinePrefix(v, LinePrefix.checkbox),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
