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
}
