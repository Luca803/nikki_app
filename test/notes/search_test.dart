import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/search.dart';

void main() {
  test(
    'searchNotes is case-insensitive over title and body; blank returns all',
    () {
      final a = Note.create().copyWith(title: 'Holiday', body: 'x');
      final b = Note.create().copyWith(title: 'y', body: 'went to the BEACH');
      final c = Note.create().copyWith(title: 'z', body: 'z');
      final d = Note.create().copyWith(title: 'beach', deleted: true);
      final all = [a, b, c, d];
      expect(searchNotes(all, 'holiday').map((n) => n.id), [a.id]);
      expect(searchNotes(all, 'beach').map((n) => n.id), [b.id]);
      expect(searchNotes([a, b, c], '  ').length, 3);
      expect(searchNotes([a, b, c], '').length, 3);
    },
  );

  Note note({String title = '', String body = '', int year = 2026}) =>
      Note.create(now: DateTime(year, 5, 10))
          .copyWith(title: title, body: body);

  List<String> ids(
    Iterable<Note> notes,
    String query, {
    SearchFilters filters = const SearchFilters(),
  }) => [for (final n in searchNotes(notes, query, filters: filters)) n.id];

  test('terms match in any order', () {
    final a = note(body: 'Oggi al mare con Anna, che estate');
    expect(ids([a], 'estate mare'), [a.id]);
    expect(ids([a], 'estate montagna'), isEmpty);
  });

  test('accents and case are ignored both ways', () {
    final accented = note(body: 'Perché no');
    final plain = note(body: 'perche');
    expect(ids([accented], 'perche'), [accented.id]);
    expect(ids([plain], 'PERCHÉ'), [plain.id]);
  });

  test('normalizeForSearch keeps length', () {
    const s = 'ÀÉÎÕÜ àéîõü Ñç';
    expect(normalizeForSearch(s).length, s.length);
    expect(normalizeForSearch(s), 'aeiou aeiou nc');
  });

  test('normalizeForSearch handles a long mixed string', () {
    const piece = 'Az09 @[`{ PERCHÉ Ωμ Д 🌊\n';
    const folded = 'az09 @[`{ perche ωμ д 🌊\n';
    final s = piece * 5000;
    expect(normalizeForSearch(s).length, s.length);
    expect(normalizeForSearch(s), folded * 5000);
  });

  group('filters', () {
    final sea = note(title: 'Mare', year: 2025);
    final hill = note(title: 'Collina', year: 2026);
    final lake = note(title: 'Lago al mare', year: 2026);
    final all = [sea, hill, lake];

    test('favorites filter', () {
      final filters = SearchFilters(favoriteIds: {sea.id, lake.id});
      expect(ids(all, '', filters: filters), [sea.id, lake.id]);
    });

    test('album filter', () {
      final filters = SearchFilters(albumNoteIds: {hill.id});
      expect(ids(all, '', filters: filters), [hill.id]);
      const emptyAlbum = SearchFilters(albumNoteIds: {});
      expect(ids(all, '', filters: emptyAlbum), isEmpty);
    });

    test('year filter', () {
      const filters = SearchFilters(year: 2026);
      expect(ids(all, '', filters: filters), [hill.id, lake.id]);
    });

    test('filters combine with text', () {
      final filters = SearchFilters(
        favoriteIds: {sea.id, hill.id, lake.id},
        albumNoteIds: {sea.id, lake.id},
        year: 2026,
      );
      expect(ids(all, 'mare', filters: filters), [lake.id]);
      expect(ids(all, 'collina', filters: filters), isEmpty);
    });

    test('isEmpty is true only with every filter off', () {
      expect(const SearchFilters().isEmpty, isTrue);
      expect(const SearchFilters(favoriteIds: {}).isEmpty, isFalse);
      expect(const SearchFilters(albumNoteIds: {}).isEmpty, isFalse);
      expect(const SearchFilters(year: 2026).isEmpty, isFalse);
    });
  });

  test('blank query with no filter returns all live notes', () {
    final a = note(title: 'a');
    final b = note(title: 'b');
    final gone = note(title: 'c').copyWith(deleted: true);
    expect(ids([b, gone, a], ' \n '), [b.id, a.id]);
  });

  test('deleted notes never match even with filters', () {
    final gone = note(title: 'mare').copyWith(deleted: true);
    final filters = SearchFilters(
      favoriteIds: {gone.id},
      albumNoteIds: {gone.id},
      year: 2026,
    );
    expect(ids([gone], 'mare', filters: filters), isEmpty);
  });

  test('matchRanges maps back to original text', () {
    expect(matchRanges('Perché no, perché sì', 'perche'), [(0, 6), (11, 17)]);
    expect(matchRanges('mareggiata', 'mare mareg'), [(0, 5)]);
    expect(matchRanges('aaa', 'aa'), [(0, 3)]);
    expect(matchRanges('mare', '  '), isEmpty);
  });
}
