import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/note.dart';
import '../../notes/note_repository.dart';
import '../dates.dart';
import '../editor/editing_ops.dart';
import '../editor/format_toolbar.dart';
import '../editor/markdown_controller.dart';
import '../editor/markdown_styler.dart';
import '../organizer_update.dart';
import '../preferences.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/album_picker_sheet.dart';
import '../widgets/day_calendar.dart';
import '../widgets/tag_chips.dart';
import '../widgets/tag_picker_sheet.dart';

const _saveDelay = Duration(seconds: 1);

/// Edits the note [id], or a new note when [id] is `new`.
///
/// Changes are saved 1 s after the last edit, when leaving the screen and
/// when the app goes to the background. A new note is first saved once it
/// has some text; a new note left empty is never saved.
///
/// With [albumId], the note is added to that album once first saved.
class NoteEditorScreen extends ConsumerStatefulWidget {
  const NoteEditorScreen({super.key, required this.id, this.albumId});

  final String id;
  final String? albumId;

  @override
  ConsumerState<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends ConsumerState<NoteEditorScreen> {
  late final AppServices _services;
  late final NoteRepository _repo;

  /// The last saved version (for a new note not yet saved: the in-memory
  /// note). Null when [NoteEditorScreen.id] does not exist.
  Note? _saved;

  /// Whether [_saved] is in the repository.
  bool _persisted = false;
  bool _deleted = false;

  late final TextEditingController _title;
  late final MarkdownEditingController _body;
  final _bodyFocus = FocusNode();
  late DateTime _entryDate;

  /// Body value seen by the last listener call, for [continueList].
  late TextEditingValue _prevBody;
  bool _applyingEdit = false;
  late String _prevTitle;

  Timer? _debounce;

  /// Saves run one after another, so a later save sees the earlier result.
  Future<void> _chain = Future.value();
  late final AppLifecycleListener _lifecycle;
  late final LockController _lock;
  ScaffoldMessengerState? _messenger;

  /// The current strings, for messages shown after the screen is gone.
  late AppLocalizations _l;

  @override
  void initState() {
    super.initState();
    _services = ref.read(appServicesProvider);
    _repo = _services.notes;
    if (widget.id == 'new') {
      _saved = Note.create();
    } else {
      _saved = _repo.byId(widget.id);
      _persisted = _saved != null;
    }
    final n = _saved;
    _entryDate = n?.entryDate ?? DateTime.now();
    _title = TextEditingController(text: n?.title ?? '')
      ..addListener(_onTitleChanged);
    _prevTitle = _title.text;
    _body = MarkdownEditingController(
      text: n?.body ?? '',
      palette: const MarkdownPalette(
        text: NikkiColors.text,
        dim: NikkiColors.textDim,
        accent: NikkiColors.accent,
      ),
    )..addListener(_onBodyChanged);
    _prevBody = _body.value;
    // The toolbar shows while the body is being edited.
    _bodyFocus.addListener(() {
      if (mounted) setState(() {});
    });
    _lifecycle = AppLifecycleListener(onPause: _save, onHide: _save);
    // Auto-lock waits for this, so the last edits are saved before the DEK
    // is dropped.
    _lock = ref.read(lockProvider.notifier)..addFlushHook(_save);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
    _l = AppLocalizations.of(context);
  }

  @override
  void dispose() {
    // Takes its snapshot now, before the controllers go away.
    _save();
    _lock.removeFlushHook(_save);
    _lifecycle.dispose();
    _title.dispose();
    _body.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  void _onTitleChanged() {
    if (_title.text == _prevTitle) return;
    _prevTitle = _title.text;
    _scheduleSave();
  }

  void _onBodyChanged() {
    if (_applyingEdit) return;
    final before = _prevBody;
    _prevBody = _body.value;
    if (before.text == _body.text) return;
    // Only a single typed character can be an Enter worth continuing.
    if (_body.text.length == before.text.length + 1) {
      final continued = continueList(before, _body.value);
      if (continued != null) _setBody(continued);
    }
    _scheduleSave();
  }

  /// Replaces the body value without re-entering [_onBodyChanged].
  void _setBody(TextEditingValue v) {
    _applyingEdit = true;
    try {
      _body.value = v;
    } finally {
      _applyingEdit = false;
    }
    _prevBody = _body.value;
  }

  void _onBodyTap() {
    final s = _body.selection;
    if (!s.isValid || !s.isCollapsed) return;
    final toggled = toggleCheckboxAt(_body.value, s.baseOffset);
    if (toggled == null) return;
    _setBody(toggled);
    _scheduleSave();
  }

  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(_saveDelay, _save);
  }

  /// Queues a save of the current text and date. Never throws.
  Future<void> _save() {
    _debounce?.cancel();
    if (_saved == null || _deleted) return _chain;
    final title = _title.text;
    final body = _body.text;
    final date = _entryDate;
    return _chain = _chain.then((_) => _write(title, body, date));
  }

  Future<void> _write(String title, String body, DateTime date) async {
    final base = _saved!;
    if (_deleted) return;
    if (title == base.title && body == base.body && date == base.entryDate) {
      return;
    }
    if (!_persisted && title.trim().isEmpty && body.trim().isEmpty) return;
    final note = base.copyWith(
      title: title,
      body: body,
      entryDate: date,
      updatedAt: DateTime.now().toUtc(),
    );
    final firstSave = !_persisted;
    try {
      await _repo.save(note);
      _saved = note;
      _persisted = true;
      // Re-embeds it and recomputes its theme tags, debounced.
      _services.ai.onNoteSaved(note);
      if (mounted) setState(() {});
    } catch (_) {
      _messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(_l.saveFailed)));
      return;
    }
    final albumId = widget.albumId;
    if (firstSave && albumId != null) {
      // The screen may be gone already (saved on leaving).
      await saveOrganizerChange(
        _services,
        (o) => o.addToAlbum(albumId, [note.id]),
        onError: () => _messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(_l.errorGeneric))),
      );
    }
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  Future<void> _pickDate() async {
    final markers = <DateTime, List<Note>>{};
    for (final n in ref.read(notesProvider).value ?? const <Note>[]) {
      markers.putIfAbsent(n.entryDate, () => []).add(n);
    }
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      backgroundColor: NikkiColors.surface,
      builder: (context) => _DateSheet(
        selected: _entryDate,
        format: ref.read(displayPrefsProvider).dateFormat,
        markers: markers,
      ),
    );
    if (picked == null || !mounted) return;
    final day = DateTime(picked.year, picked.month, picked.day);
    if (day == _entryDate) return;
    setState(() => _entryDate = day);
    _scheduleSave();
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l = AppLocalizations.of(context);
        return AlertDialog(
          title: Text(l.deleteNoteTitle),
          content: Text(l.deleteNoteBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l.cancel),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: NikkiColors.danger),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l.delete),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    _debounce?.cancel();
    _deleted = true;
    await _chain;
    try {
      if (_persisted) {
        await _repo.delete(_saved!.id);
        _services.ai.onNoteDeleted(_saved!.id);
      }
    } catch (_) {
      _deleted = false;
      _messenger?.showSnackBar(SnackBar(content: Text(_l.deleteFailed)));
      return;
    }
    if (mounted) _close();
  }

  void _focusBodyEnd() {
    _bodyFocus.requestFocus();
    _body.selection = TextSelection.collapsed(offset: _body.text.length);
  }

  @override
  Widget build(BuildContext context) {
    final note = _saved;
    final l = AppLocalizations.of(context);
    if (note == null) {
      return Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: _close)),
        body: Center(child: Text(l.noteMissing)),
      );
    }
    final dateLocale = appDateLocale(context);
    final dateFormat = ref.watch(displayPrefsProvider).dateFormat;
    final theme = Theme.of(context).textTheme;
    final organizer = ref.watch(organizerProvider).value;
    final favorite = organizer?.isFavorite(note.id) ?? false;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _save();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _close),
          actions: [
            IconButton(
              key: const ValueKey('editor-favorite'),
              tooltip: favorite ? l.removeFromFavorites : l.addToFavorites,
              icon: Icon(
                favorite ? Icons.favorite : Icons.favorite_border,
                color: favorite ? NikkiColors.accent : null,
              ),
              // Only a saved note can be a favorite.
              onPressed: _persisted
                  ? () => updateOrganizer(
                      context,
                      ref.read(appServicesProvider),
                      (o) => o.setFavorite([note.id], !favorite),
                    )
                  : null,
            ),
            PopupMenuButton<void>(
              tooltip: l.moreOptions,
              itemBuilder: (_) => [
                PopupMenuItem<void>(
                  // Only a saved note can be in an album.
                  enabled: _persisted,
                  onTap: () => showAlbumPickerSheet(context, ref, {note.id}),
                  child: Text(l.addToAlbum),
                ),
                PopupMenuItem<void>(
                  onTap: _confirmDelete,
                  child: Text(l.delete),
                ),
              ],
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // The hint names the field only while it is
                            // empty; screen readers need the name always.
                            Semantics(
                              label: l.noteTitle,
                              child: TextField(
                                key: const ValueKey('note-title'),
                                controller: _title,
                                maxLines: null,
                                keyboardType: TextInputType.text,
                                textInputAction: TextInputAction.next,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                onSubmitted: (_) => _bodyFocus.requestFocus(),
                                style: theme.headlineSmall?.copyWith(
                                  color: NikkiColors.text,
                                ),
                                // At least 48 dp tall, so the title is easy to tap.
                                textAlignVertical: TextAlignVertical.center,
                                decoration: InputDecoration.collapsed(
                                  hintText: l.noteTitle,
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            ActionChip(
                              key: const ValueKey('entry-date'),
                              tooltip: l.changeDate,
                              avatar: const Icon(Icons.event, size: 18),
                              label: Text(formatDate(_entryDate, dateFormat)),
                              onPressed: _pickDate,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              l.noteCreatedEdited(
                                formatDateTime(
                                  note.createdAt,
                                  dateFormat,
                                  dateLocale,
                                ),
                                formatDateTime(
                                  note.updatedAt,
                                  dateFormat,
                                  dateLocale,
                                ),
                              ),
                              style: theme.bodySmall?.copyWith(
                                color: NikkiColors.textDim,
                              ),
                            ),
                            const SizedBox(height: 8),
                            // Only a saved note can have tags. The row is
                            // there before, so saving does not move the text.
                            EditorTagChips(
                              tags: organizer == null
                                  ? const []
                                  : noteTagLabels(l, organizer, note.id),
                              onRemove: (key) => updateOrganizer(
                                context,
                                _services,
                                (o) => o.removeTag([note.id], key),
                              ),
                              onAdd: _persisted
                                  ? () => showTagPickerSheet(context, ref, {
                                      note.id,
                                    })
                                  : null,
                              addHint: _persisted
                                  ? l.addTag
                                  : l.addTagAfterSave,
                            ),
                            const SizedBox(height: 8),
                            Semantics(
                              label: l.noteBody,
                              child: TextField(
                                key: const ValueKey('note-body'),
                                controller: _body,
                                focusNode: _bodyFocus,
                                autofocus: widget.id == 'new',
                                maxLines: null,
                                expands: false,
                                keyboardType: TextInputType.multiline,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                onTap: _onBodyTap,
                                style: theme.bodyLarge?.copyWith(
                                  color: NikkiColors.text,
                                  height: 1.4,
                                ),
                                decoration: InputDecoration.collapsed(
                                  hintText: l.noteBodyHint,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Tapping anywhere below the text continues writing at
                    // its end: the area fills the rest of the screen.
                    SliverFillRemaining(
                      hasScrollBody: false,
                      // Touch convenience only: screen readers reach the
                      // body field itself.
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: _focusBodyEnd,
                        child: const SizedBox(
                          height: 160,
                          width: double.infinity,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_bodyFocus.hasFocus) FormatToolbar(controller: _body),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet with the calendar; its header shows the selected date in the
/// chosen format. Pops with the picked day.
class _DateSheet extends StatelessWidget {
  const _DateSheet({
    required this.selected,
    required this.format,
    required this.markers,
  });

  final DateTime selected;
  final DateFormatChoice format;
  final Map<DateTime, List<Note>> markers;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        formatDate(selected, format),
        key: const ValueKey('selected-date'),
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(color: NikkiColors.text),
      ),
      const SizedBox(height: 8),
      DayCalendar(
        selected: selected,
        markers: markers,
        onSelected: (d) => Navigator.of(context).pop(d),
      ),
    ],
  );
}
