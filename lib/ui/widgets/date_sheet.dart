import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/note.dart';
import '../dates.dart';
import '../preferences.dart';
import '../theme.dart';
import 'day_calendar.dart';

/// Asks for a day, typed in [format] or tapped on a calendar that starts at
/// [selected] and dots the days in [markers]. Null when dismissed.
Future<DateTime?> showDateSheet(
  BuildContext context, {
  required DateTime selected,
  required DateFormatChoice format,
  required Map<DateTime, List<Note>> markers,
}) => showModalBottomSheet<DateTime>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  // Tall enough to stay above the keyboard.
  isScrollControlled: true,
  backgroundColor: NikkiColors.surface,
  builder: (_) =>
      _DateSheet(selected: selected, format: format, markers: markers),
);

class _DateSheet extends StatefulWidget {
  const _DateSheet({
    required this.selected,
    required this.format,
    required this.markers,
  });

  final DateTime selected;
  final DateFormatChoice format;
  final Map<DateTime, List<Note>> markers;

  @override
  State<_DateSheet> createState() => _DateSheetState();
}

class _DateSheetState extends State<_DateSheet> {
  late final _text = TextEditingController(
    text: formatDate(widget.selected, widget.format),
  );
  final _focus = FocusNode();

  /// The day in the field; null while it is not a valid date.
  late DateTime? _typed = widget.selected;

  /// The day on the calendar: the last valid one.
  late DateTime _shown = widget.selected;
  bool _showError = false;

  @override
  void initState() {
    super.initState();
    // Typing replaces the whole date.
    _focus.addListener(() {
      if (!_focus.hasFocus) return;
      _text.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _text.text.length,
      );
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String text) => setState(() {
    _typed = parseDate(text, widget.format);
    _shown = _typed ?? _shown;
    // Not while the date is still being typed.
    _showError = _typed == null && text.length >= widget.format.pattern.length;
  });

  void _confirm() {
    final day = _typed;
    if (day == null) {
      setState(() => _showError = true);
      return;
    }
    Navigator.of(context).pop(day);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('selected-date'),
                    controller: _text,
                    focusNode: _focus,
                    keyboardType: TextInputType.datetime,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [DateInputFormatter(widget.format)],
                    decoration: InputDecoration(
                      labelText: l.noteDate,
                      hintText: l.dateHint(widget.format.name),
                      errorText: _showError ? l.invalidDate : null,
                      errorMaxLines: 2,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: _onChanged,
                    // Not onSubmitted, which also closes the keyboard when
                    // the date is wrong.
                    onEditingComplete: _confirm,
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FilledButton(
                    onPressed: _typed == null ? null : _confirm,
                    child: Text(l.done),
                  ),
                ),
              ],
            ),
          ),
          DayCalendar(
            selected: _shown,
            markers: widget.markers,
            onSelected: (d) => Navigator.of(context).pop(d),
          ),
        ],
      ),
    );
  }
}
