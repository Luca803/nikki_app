import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/ui/theme.dart';

import 'flow_helpers.dart';

Note noteAt(DateTime local, String title, [String body = '']) =>
    Note.create(now: local).copyWith(title: title, body: body);

final lisbon = noteAt(DateTime(2025, 6, 1, 8), 'Lisbon', 'Perché il mare');
final porto = noteAt(DateTime(2025, 7, 1, 8), 'Porto', 'rain');
final home = noteAt(DateTime(2026, 2, 1, 8), 'Home', 'il mare da casa');

Finder card(Note n) => find.byKey(ValueKey('note-${n.id}'));

final favoritesChip = find.byKey(const ValueKey('filter-favorites'));

Finder yearChip(int year) => find.byKey(ValueKey('filter-year-$year'));

Finder albumChip(Album a) => find.byKey(ValueKey('filter-album-${a.id}'));

final searchField = find.byKey(const ValueKey('search-field'));

/// Spans drawn in the accent color, bold.
List<String> highlighted(WidgetTester tester) {
  final found = <String>[];
  for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
    text.text.visitChildren((span) {
      if (span is TextSpan &&
          span.text != null &&
          span.style?.color == NikkiColors.accent &&
          span.style?.fontWeight == FontWeight.bold) {
        found.add(span.text!);
      }
      return true;
    });
  }
  return found;
}

/// Starts on the timeline with search open, three notes over two years, an
/// album holding Porto and Home, and Lisbon as a favorite.
Future<Album> openSearch(WidgetTester tester) async {
  late Album trips;
  await startUnlocked(
    tester,
    notes: [lisbon, porto, home],
    prepare: (s) async {
      await s.notes.loadAll();
      await s.organizer.load();
      await s.organizer.update(
        (o) => o.addAlbum(name: 'Trips', emoji: '🌊', color: 0),
      );
      trips = s.organizer.current.albums.single;
      await s.organizer.update(
        (o) => o.addToAlbum(trips.id, [porto.id, home.id]).setFavorite([
          lisbon.id,
        ], true),
      );
    },
  );
  await tester.tap(find.byTooltip('Search'));
  await tester.pumpAndSettle();
  return trips;
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String query) async {
  await tester.enterText(searchField, query);
  await tester.pumpAndSettle();
}

void expectCards(Iterable<Note> shown) {
  for (final n in [lisbon, porto, home]) {
    expect(
      card(n),
      shown.contains(n) ? findsOneWidget : findsNothing,
      reason: n.title,
    );
  }
}

/// Whether the cards show their date, as search results do.
Finder get datedCards => find.textContaining(' · ');

void main() {
  testWidgets('chips list favorites, albums and the years with notes, '
      'newest first', (tester) async {
    final trips = await openSearch(tester);
    expect(favoritesChip, findsOneWidget);
    expect(
      find.descendant(of: albumChip(trips), matching: find.text('🌊 Trips')),
      findsOneWidget,
    );
    expect(yearChip(2026), findsOneWidget);
    expect(yearChip(2025), findsOneWidget);
    expect(yearChip(2024), findsNothing);
    expect(
      tester.getTopLeft(yearChip(2026)).dx,
      lessThan(tester.getTopLeft(yearChip(2025)).dx),
    );
    // Nothing typed and no chip: the timeline with its day headers.
    expectCards([lisbon, porto, home]);
    expect(datedCards, findsNothing);
  });

  testWidgets('a year chip narrows the query', (tester) async {
    await openSearch(tester);
    await type(tester, 'mare');
    expectCards([lisbon, home]);
    await tap(tester, yearChip(2025));
    expectCards([lisbon]);
    // Selecting another year replaces it; tapping it again clears it.
    await tap(tester, yearChip(2026));
    expectCards([home]);
    await tap(tester, yearChip(2026));
    expectCards([lisbon, home]);
  });

  testWidgets('an album chip alone shows the album, dated, newest first', (
    tester,
  ) async {
    final trips = await openSearch(tester);
    await tap(tester, albumChip(trips));
    expectCards([porto, home]);
    expect(datedCards, findsNWidgets(2));
    expect(
      tester.getTopLeft(card(home)).dy,
      lessThan(tester.getTopLeft(card(porto)).dy),
    );
    await tap(tester, albumChip(trips));
    expectCards([lisbon, porto, home]);
    expect(datedCards, findsNothing);
  });

  testWidgets('the favorites chip combines with the others', (tester) async {
    await openSearch(tester);
    await tap(tester, favoritesChip);
    expectCards([lisbon]);
    await tap(tester, yearChip(2026));
    expectCards([]);
    expect(find.text('No notes match.'), findsOneWidget);
    await tap(tester, favoritesChip);
    expectCards([home]);
  });

  testWidgets('matches are highlighted in title and preview, ignoring '
      'accents', (tester) async {
    await openSearch(tester);
    await type(tester, 'perche lis');
    expectCards([lisbon]);
    expect(highlighted(tester), containsAll(['Lis', 'Perché']));
    await type(tester, '');
    expect(highlighted(tester), isEmpty);
  });

  testWidgets('closing search resets the filters', (tester) async {
    await openSearch(tester);
    await tap(tester, yearChip(2025));
    await tap(tester, find.byTooltip('Close search'));
    expectCards([lisbon, porto, home]);
    await tap(tester, find.byTooltip('Search'));
    expectCards([lisbon, porto, home]);
    expect(tester.widget<FilterChip>(yearChip(2025)).selected, isFalse);
  });

  testWidgets('selection works in filtered results and keeps the filter', (
    tester,
  ) async {
    await openSearch(tester);
    await tap(tester, yearChip(2025));
    await tester.longPress(card(porto));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expectCards([lisbon, porto]);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);
    expectCards([lisbon, porto]);
    expect(tester.widget<FilterChip>(yearChip(2025)).selected, isTrue);
  });

  testWidgets('a selected chip has a readable label', (tester) async {
    await openSearch(tester);
    await tap(tester, favoritesChip);
    final label = find.descendant(
      of: favoritesChip,
      matching: find.text('Favorites'),
    );
    final chip = tester.widget<FilterChip>(favoritesChip);
    expect(
      contrastRatio(paintedTextColor(tester, label), chip.selectedColor!),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('ending selection does not bring the keyboard back', (
    tester,
  ) async {
    bool fieldFocused() => tester
        .widget<EditableText>(
          find.descendant(of: searchField, matching: find.byType(EditableText)),
        )
        .focusNode
        .hasFocus;
    await openSearch(tester);
    expect(fieldFocused(), isTrue);
    await type(tester, 'mare');
    await tester.longPress(card(home));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);
    expect(searchField, findsOneWidget);
    expect(fieldFocused(), isFalse);
  });
}
