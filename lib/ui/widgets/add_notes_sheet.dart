import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/grouping.dart';
import '../../notes/note.dart';
import '../dates.dart';
import '../organizer_update.dart';
import '../preferences.dart';
import '../services.dart';
import '../screens/timeline_screen.dart';
import '../theme.dart';

/// Opens [AddNotesSheet] for the album [albumId].
Future<void> showAddNotesSheet(BuildContext context, String albumId) =>
    showModalBottomSheet<void>(
      context: context,
      // Above the bottom bar, as dialogs are, and below the status bar.
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: NikkiColors.surface,
      builder: (_) => AddNotesSheet(albumId: albumId),
    );

enum _Mode { menu, period, choose }

/// Adds notes to the album [albumId]: all notes, those whose entry day is in
/// a period (both ends included), or the ones picked from a list. Closes
/// once they are saved.
class AddNotesSheet extends ConsumerStatefulWidget {
  const AddNotesSheet({super.key, required this.albumId});

  final String albumId;

  @override
  ConsumerState<AddNotesSheet> createState() => _AddNotesSheetState();
}

class _AddNotesSheetState extends ConsumerState<AddNotesSheet> {
  _Mode _mode = _Mode.menu;
  DateTime? _from;
  DateTime? _to;
  final Set<String> _chosen = {};

  Future<void> _add(List<String> ids) async {
    // Nothing to add: no write, no backup.
    if (ids.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final added = await updateOrganizer(
      context,
      ref.read(appServicesProvider),
      (o) => o.addToAlbum(widget.albumId, ids),
    );
    if (added && mounted) Navigator.of(context).pop();
  }

  Future<void> _pick(DateTime current, void Function(DateTime) set) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => set(DateTime(picked.year, picked.month, picked.day)));
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(notesProvider).value ?? const <Note>[];
    // Newest first, as in the album.
    final ordered = [
      for (final g in groupByEntryDate(notes)) ...g.notes.reversed,
    ];
    return SafeArea(
      child: switch (_mode) {
        _Mode.menu => _menu(ordered),
        _Mode.period => _period(ordered),
        _Mode.choose => _choose(ordered),
      },
    );
  }

  Widget _menu(List<Note> notes) {
    final l = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.select_all),
          title: Text(l.allNotes),
          onTap: () => _add([for (final n in notes) n.id]),
        ),
        ListTile(
          leading: const Icon(Icons.date_range),
          title: Text(l.aPeriod),
          onTap: () => setState(() => _mode = _Mode.period),
        ),
        ListTile(
          leading: const Icon(Icons.checklist),
          title: Text(l.chooseNotes),
          onTap: () => setState(() => _mode = _Mode.choose),
        ),
      ],
    );
  }

  Widget _period(List<Note> notes) {
    final l = AppLocalizations.of(context);
    final format = ref.watch(displayPrefsProvider).dateFormat;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // Notes are newest first: the defaults span them all.
    final from = _from ?? (notes.isEmpty ? today : notes.last.entryDate);
    final to = _to ?? (notes.isEmpty ? today : notes.first.entryDate);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          key: const ValueKey('period-from'),
          leading: const Icon(Icons.event),
          title: Text(l.from),
          trailing: Text(formatDate(from, format)),
          // Keeps the period valid: a later start moves the end with it.
          onTap: () => _pick(from, (d) {
            _from = d;
            if (d.isAfter(to)) _to = d;
          }),
        ),
        ListTile(
          key: const ValueKey('period-to'),
          leading: const Icon(Icons.event),
          title: Text(l.to),
          trailing: Text(formatDate(to, format)),
          onTap: () => _pick(to, (d) {
            _to = d;
            if (d.isBefore(from)) _from = d;
          }),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: () => _add([
              for (final n in notes)
                if (!n.entryDate.isBefore(from) && !n.entryDate.isAfter(to))
                  n.id,
            ]),
            child: Text(l.addNotes),
          ),
        ),
      ],
    );
  }

  Widget _choose(List<Note> notes) {
    final l = AppLocalizations.of(context);
    final inAlbum =
        ref
            .watch(organizerProvider)
            .value
            ?.albumById(widget.albumId)
            ?.noteIds ??
        const {};
    final offered = [
      for (final n in notes)
        if (!inAlbum.contains(n.id)) n,
    ];
    _chosen.retainAll({for (final n in offered) n.id});
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: offered.length,
              itemBuilder: (context, i) {
                final id = offered[i].id;
                return NoteCard(
                  note: offered[i],
                  showDate: true,
                  selected: _chosen.contains(id),
                  onTap: () => setState(() {
                    if (!_chosen.remove(id)) _chosen.add(id);
                  }),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _chosen.isEmpty ? null : () => _add([..._chosen]),
              child: Text(l.addNotes),
            ),
          ),
        ],
      ),
    );
  }
}
