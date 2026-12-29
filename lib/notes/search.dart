import 'dart:typed_data';

import 'note.dart';

/// Lowercases [s] and strips Latin diacritics. Works one code unit at a time,
/// so the result has the same length as [s] and indices map 1:1.
///
/// Runs on every keystroke over every note: ASCII allocates nothing per
/// character.
String normalizeForSearch(String s) {
  final out = Uint16List(s.length);
  for (var i = 0; i < s.length; i++) {
    final unit = s.codeUnitAt(i);
    if (unit < 0x80) {
      // A-Z to a-z.
      out[i] = unit >= 0x41 && unit <= 0x5A ? unit + 0x20 : unit;
    } else {
      out[i] = _baseLetters[unit] ?? _lower(unit);
    }
  }
  return String.fromCharCodes(out);
}

/// The lowercase of [unit], or [unit] itself if that is not one code unit.
int _lower(int unit) {
  final lower = String.fromCharCode(unit).toLowerCase();
  return lower.length == 1 ? lower.codeUnitAt(0) : unit;
}

/// Filters ANDed with the text query. A null field means that filter is off.
class SearchFilters {
  const SearchFilters({
    this.favoriteIds,
    this.albumNoteIds,
    this.year,
    this.tagNoteIds,
  });

  final Set<String>? favoriteIds;
  final Set<String>? albumNoteIds;
  final int? year;

  /// The notes showing the selected tag.
  final Set<String>? tagNoteIds;

  bool get isEmpty =>
      favoriteIds == null &&
      albumNoteIds == null &&
      year == null &&
      tagNoteIds == null;

  bool _matches(Note n) =>
      (favoriteIds?.contains(n.id) ?? true) &&
      (albumNoteIds?.contains(n.id) ?? true) &&
      (year == null || n.entryDate.year == year) &&
      (tagNoteIds?.contains(n.id) ?? true);
}

/// Notes whose title or body contains every term of [query], ignoring case,
/// accents and term order, and that pass [filters]. Deleted notes are
/// excluded; a blank query matches every note. Keeps the input order.
List<Note> searchNotes(
  Iterable<Note> notes,
  String query, {
  SearchFilters filters = const SearchFilters(),
}) {
  final terms = _terms(query);
  bool hasTerms(Note n) {
    if (terms.isEmpty) return true;
    final title = normalizeForSearch(n.title);
    // Only normalized if the title alone lacks a term.
    late final body = normalizeForSearch(n.body);
    return terms.every((t) => title.contains(t) || body.contains(t));
  }

  return [
    for (final n in notes)
      if (!n.deleted && filters._matches(n) && hasTerms(n)) n,
  ];
}

/// Sorted, non-overlapping ranges of [text] covering every occurrence of every
/// term of [query]; overlapping and touching occurrences are merged.
List<(int start, int end)> matchRanges(String text, String query) {
  final haystack = normalizeForSearch(text);
  final found = <(int, int)>[];
  for (final term in _terms(query)) {
    for (
      var i = haystack.indexOf(term);
      i >= 0;
      i = haystack.indexOf(term, i + 1)
    ) {
      found.add((i, i + term.length));
    }
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  final merged = <(int, int)>[];
  for (final (start, end) in found) {
    if (merged.isNotEmpty && start <= merged.last.$2) {
      if (end > merged.last.$2) merged.last = (merged.last.$1, end);
    } else {
      merged.add((start, end));
    }
  }
  return merged;
}

List<String> _terms(String query) => [
  for (final t in normalizeForSearch(query).split(RegExp(r'\s+')))
    if (t.isNotEmpty) t,
];

/// Accented letters of Latin-1 Supplement and Latin Extended-A, both cases,
/// to their lowercase ASCII base letter.
const Map<int, int> _baseLetters = {
  0x00C0: 0x61, // À
  0x00C1: 0x61, // Á
  0x00C2: 0x61, // Â
  0x00C3: 0x61, // Ã
  0x00C4: 0x61, // Ä
  0x00C5: 0x61, // Å
  0x00C7: 0x63, // Ç
  0x00C8: 0x65, // È
  0x00C9: 0x65, // É
  0x00CA: 0x65, // Ê
  0x00CB: 0x65, // Ë
  0x00CC: 0x69, // Ì
  0x00CD: 0x69, // Í
  0x00CE: 0x69, // Î
  0x00CF: 0x69, // Ï
  0x00D0: 0x64, // Ð
  0x00D1: 0x6E, // Ñ
  0x00D2: 0x6F, // Ò
  0x00D3: 0x6F, // Ó
  0x00D4: 0x6F, // Ô
  0x00D5: 0x6F, // Õ
  0x00D6: 0x6F, // Ö
  0x00D8: 0x6F, // Ø
  0x00D9: 0x75, // Ù
  0x00DA: 0x75, // Ú
  0x00DB: 0x75, // Û
  0x00DC: 0x75, // Ü
  0x00DD: 0x79, // Ý
  0x00E0: 0x61, // à
  0x00E1: 0x61, // á
  0x00E2: 0x61, // â
  0x00E3: 0x61, // ã
  0x00E4: 0x61, // ä
  0x00E5: 0x61, // å
  0x00E7: 0x63, // ç
  0x00E8: 0x65, // è
  0x00E9: 0x65, // é
  0x00EA: 0x65, // ê
  0x00EB: 0x65, // ë
  0x00EC: 0x69, // ì
  0x00ED: 0x69, // í
  0x00EE: 0x69, // î
  0x00EF: 0x69, // ï
  0x00F0: 0x64, // ð
  0x00F1: 0x6E, // ñ
  0x00F2: 0x6F, // ò
  0x00F3: 0x6F, // ó
  0x00F4: 0x6F, // ô
  0x00F5: 0x6F, // õ
  0x00F6: 0x6F, // ö
  0x00F8: 0x6F, // ø
  0x00F9: 0x75, // ù
  0x00FA: 0x75, // ú
  0x00FB: 0x75, // û
  0x00FC: 0x75, // ü
  0x00FD: 0x79, // ý
  0x00FF: 0x79, // ÿ
  0x0100: 0x61, // Ā
  0x0101: 0x61, // ā
  0x0102: 0x61, // Ă
  0x0103: 0x61, // ă
  0x0104: 0x61, // Ą
  0x0105: 0x61, // ą
  0x0106: 0x63, // Ć
  0x0107: 0x63, // ć
  0x0108: 0x63, // Ĉ
  0x0109: 0x63, // ĉ
  0x010A: 0x63, // Ċ
  0x010B: 0x63, // ċ
  0x010C: 0x63, // Č
  0x010D: 0x63, // č
  0x010E: 0x64, // Ď
  0x010F: 0x64, // ď
  0x0110: 0x64, // Đ
  0x0111: 0x64, // đ
  0x0112: 0x65, // Ē
  0x0113: 0x65, // ē
  0x0114: 0x65, // Ĕ
  0x0115: 0x65, // ĕ
  0x0116: 0x65, // Ė
  0x0117: 0x65, // ė
  0x0118: 0x65, // Ę
  0x0119: 0x65, // ę
  0x011A: 0x65, // Ě
  0x011B: 0x65, // ě
  0x011C: 0x67, // Ĝ
  0x011D: 0x67, // ĝ
  0x011E: 0x67, // Ğ
  0x011F: 0x67, // ğ
  0x0120: 0x67, // Ġ
  0x0121: 0x67, // ġ
  0x0122: 0x67, // Ģ
  0x0123: 0x67, // ģ
  0x0124: 0x68, // Ĥ
  0x0125: 0x68, // ĥ
  0x0126: 0x68, // Ħ
  0x0127: 0x68, // ħ
  0x0128: 0x69, // Ĩ
  0x0129: 0x69, // ĩ
  0x012A: 0x69, // Ī
  0x012B: 0x69, // ī
  0x012C: 0x69, // Ĭ
  0x012D: 0x69, // ĭ
  0x012E: 0x69, // Į
  0x012F: 0x69, // į
  0x0130: 0x69, // İ
  0x0131: 0x69, // ı
  0x0134: 0x6A, // Ĵ
  0x0135: 0x6A, // ĵ
  0x0136: 0x6B, // Ķ
  0x0137: 0x6B, // ķ
  0x0139: 0x6C, // Ĺ
  0x013A: 0x6C, // ĺ
  0x013B: 0x6C, // Ļ
  0x013C: 0x6C, // ļ
  0x013D: 0x6C, // Ľ
  0x013E: 0x6C, // ľ
  0x013F: 0x6C, // Ŀ
  0x0140: 0x6C, // ŀ
  0x0141: 0x6C, // Ł
  0x0142: 0x6C, // ł
  0x0143: 0x6E, // Ń
  0x0144: 0x6E, // ń
  0x0145: 0x6E, // Ņ
  0x0146: 0x6E, // ņ
  0x0147: 0x6E, // Ň
  0x0148: 0x6E, // ň
  0x014C: 0x6F, // Ō
  0x014D: 0x6F, // ō
  0x014E: 0x6F, // Ŏ
  0x014F: 0x6F, // ŏ
  0x0150: 0x6F, // Ő
  0x0151: 0x6F, // ő
  0x0154: 0x72, // Ŕ
  0x0155: 0x72, // ŕ
  0x0156: 0x72, // Ŗ
  0x0157: 0x72, // ŗ
  0x0158: 0x72, // Ř
  0x0159: 0x72, // ř
  0x015A: 0x73, // Ś
  0x015B: 0x73, // ś
  0x015C: 0x73, // Ŝ
  0x015D: 0x73, // ŝ
  0x015E: 0x73, // Ş
  0x015F: 0x73, // ş
  0x0160: 0x73, // Š
  0x0161: 0x73, // š
  0x0162: 0x74, // Ţ
  0x0163: 0x74, // ţ
  0x0164: 0x74, // Ť
  0x0165: 0x74, // ť
  0x0166: 0x74, // Ŧ
  0x0167: 0x74, // ŧ
  0x0168: 0x75, // Ũ
  0x0169: 0x75, // ũ
  0x016A: 0x75, // Ū
  0x016B: 0x75, // ū
  0x016C: 0x75, // Ŭ
  0x016D: 0x75, // ŭ
  0x016E: 0x75, // Ů
  0x016F: 0x75, // ů
  0x0170: 0x75, // Ű
  0x0171: 0x75, // ű
  0x0172: 0x75, // Ų
  0x0173: 0x75, // ų
  0x0174: 0x77, // Ŵ
  0x0175: 0x77, // ŵ
  0x0176: 0x79, // Ŷ
  0x0177: 0x79, // ŷ
  0x0178: 0x79, // Ÿ
  0x0179: 0x7A, // Ź
  0x017A: 0x7A, // ź
  0x017B: 0x7A, // Ż
  0x017C: 0x7A, // ż
  0x017D: 0x7A, // Ž
  0x017E: 0x7A, // ž
  0x017F: 0x73, // ſ
};
