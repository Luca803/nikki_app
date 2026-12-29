import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../organizer/organizer.dart';
import '../theme.dart';

/// The emoji an album can have.
const albumEmojis = [
  '📔', '✈️', '🌊', '🏔️', '🌸', '🌿', '🍂', '❄️', '☀️', '🌙', //
  '⭐', '🔥', '💡', '🎵', '🎨', '📚', '✏️', '💼', '🏠', '🍳', //
  '☕', '🍷', '🎉', '🎁', '💪', '🧘', '🚲', '⚽', '🐶', '🐱', //
  '👶', '👪', '💕', '😊', '😢', '🙏', '🌈', '🗺️', '📷', '🎬', //
];

/// What the album dialog returns: a trimmed, non-empty [name], an [emoji]
/// from [albumEmojis] and a palette index [color].
class AlbumDraft {
  const AlbumDraft({
    required this.name,
    required this.emoji,
    required this.color,
  });

  final String name;
  final String emoji;
  final int color;
}

/// Asks for a new album, or edits [initial]. Null when cancelled.
Future<AlbumDraft?> showAlbumDialog(BuildContext context, {Album? initial}) =>
    showDialog<AlbumDraft>(
      context: context,
      builder: (_) => _AlbumDialog(initial: initial),
    );

/// [organizer] with a new album made from [draft] that holds [noteIds].
Organizer addAlbumWithNotes(
  Organizer organizer,
  AlbumDraft draft,
  Iterable<String> noteIds,
) {
  final before = {for (final a in organizer.albums) a.id};
  final added = organizer.addAlbum(
    name: draft.name,
    emoji: draft.emoji,
    color: draft.color,
  );
  final id = added.albums.firstWhere((a) => !before.contains(a.id)).id;
  return added.addToAlbum(id, noteIds);
}

class _AlbumDialog extends StatefulWidget {
  const _AlbumDialog({this.initial});

  final Album? initial;

  @override
  State<_AlbumDialog> createState() => _AlbumDialogState();
}

class _AlbumDialogState extends State<_AlbumDialog> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '')
    ..addListener(() => setState(() {}));
  late String _emoji = widget.initial?.emoji ?? albumEmojis.first;
  late int _color = widget.initial?.color ?? 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context)
      .pop(AlbumDraft(name: _name.text.trim(), emoji: _emoji, color: _color));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final canSave = _name.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(widget.initial == null ? l.newAlbum : l.editAlbum),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('album-name'),
            controller: _name,
            autofocus: widget.initial == null,
            textCapitalization: TextCapitalization.sentences,
            // Counted in UTF-16 code units, as the organizer checks it;
            // TextField.maxLength counts characters.
            inputFormatters: [_Utf16LengthLimit(albumNameMaxLength)],
            decoration: InputDecoration(
              labelText: l.albumName,
              counterText: '${_name.text.length}/$albumNameMaxLength',
            ),
            onSubmitted: (_) {
              if (canSave) _save();
            },
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final e in albumEmojis)
                _Choice(
                  key: ValueKey('emoji-$e'),
                  selected: e == _emoji,
                  onTap: () => setState(() => _emoji = e),
                  child: Text(e, style: const TextStyle(fontSize: 24)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final (i, c) in NikkiColors.albumPalette.indexed)
                _Choice(
                  key: ValueKey('color-$i'),
                  label: l.albumColor(i + 1),
                  selected: i == _color,
                  onTap: () => setState(() => _color = i),
                  child: CircleAvatar(radius: 16, backgroundColor: c),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        TextButton(onPressed: canSave ? _save : null, child: Text(l.save)),
      ],
    );
  }
}

/// A 48 dp choice with a ring when [selected].
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.label,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? NikkiColors.accent : Colors.transparent,
            width: 2,
          ),
        ),
        child: child,
      ),
    ),
  );
}

/// Rejects an edit that would make the text longer than [max] UTF-16 code
/// units (so a pasted long name leaves the field as it was).
class _Utf16LengthLimit extends TextInputFormatter {
  _Utf16LengthLimit(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.text.length > max ? oldValue : newValue;
}
