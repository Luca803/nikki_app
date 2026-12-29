import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/ai/ai_service.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/ui/screens/timeline_screen.dart' show NoteCard;
import 'package:nikki/ui/services.dart';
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

/// One call to [FakeAi.searchByMeaning].
class MeaningCall {
  MeaningCall(this.query, this.exclude, this.passesFilters);

  final String query;
  final Set<String> exclude;
  final bool Function(String) passesFilters;
  final answer = Completer<List<String>>();
}

/// Records the searches; with [ids] set it answers them at once, else the
/// test completes [MeaningCall.answer].
class FakeAi extends Fake implements AiService {
  FakeAi({this.ids, this.initial = const AiStatus(AiPhase.ready)});

  List<Note>? ids;
  final AiStatus initial;
  final calls = <MeaningCall>[];
  final _status = StreamController<AiStatus>.broadcast();
  late AiStatus _current = initial;

  @override
  AiStatus get current => _current;

  @override
  Stream<AiStatus> get status => _status.stream;

  void emit(AiStatus s) => _status.add(_current = s);

  @override
  Future<List<String>> searchByMeaning(
    String query, {
    required Set<String> exclude,
    required bool Function(String) passesFilters,
  }) {
    final call = MeaningCall(query, exclude, passesFilters);
    calls.add(call);
    final ids = this.ids;
    if (ids != null) {
      // As the service does: no excluded or filtered notes.
      call.answer.complete([
        for (final n in ids)
          if (!exclude.contains(n.id) && passesFilters(n.id)) n.id,
      ]);
    }
    return call.answer.future;
  }
}

const debounce = Duration(milliseconds: 300);

/// Starts on the timeline with search open, three notes over two years, an
/// album holding Porto and Home, and Lisbon as a favorite.
Future<Album> openSearch(
  WidgetTester tester, {
  FakeAi? ai,
  Organizer Function(Organizer o)? tag,
}) async {
  late Album trips;
  await startUnlocked(
    tester,
    notes: [lisbon, porto, home],
    overrides: <Override>[
      if (ai != null) aiServiceProvider.overrideWithValue(ai),
    ],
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
      if (tag != null) await s.organizer.update(tag);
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

/// Types [query] and waits past the debounce.
Future<void> typeAndWait(WidgetTester tester, String query) async {
  await tester.enterText(searchField, query);
  await tester.pump();
  await tester.pump(debounce);
  await tester.pumpAndSettle();
}

/// Changes the model status, then waits past the debounce.
Future<void> emit(WidgetTester tester, FakeAi ai, AiStatus status) async {
  ai.emit(status);
  await tester.pumpAndSettle();
  await tester.pump(debounce);
  await tester.pumpAndSettle();
}

final byMeaning = find.text('By meaning');

Finder tagChip(String key) => find.byKey(ValueKey('filter-tag-$key'));

Future<void> tapChip(WidgetTester tester, Finder chip) async {
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tap(tester, chip);
  await tester.pump(debounce);
  await tester.pumpAndSettle();
}

double top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

/// Invented tags: a theme on Lisbon (model) and Porto (user), one removed
/// from Home, and personal tags on Home and Porto.
Organizer tagged(Organizer o) {
  var next = o
      .addPersonalTag(name: 'Zaino', now: DateTime(2025))
      .addPersonalTag(name: 'Barche', now: DateTime(2026))
      .addPersonalTag(name: 'Unused');
  final zaino = next.personalTags[0].id, barche = next.personalTags[1].id;
  next = next
      .setAutoTags(lisbon.id, {'salute'})
      .addTag([porto.id], 'salute')
      .setAutoTags(home.id, {'sonno'})
      .removeTag([home.id], 'sonno')
      .addTag([home.id], zaino)
      .addTag([porto.id], barche)
      .addTag([home.id], 'lavoro')
      // A deleted note's tag gets no chip.
      .addTag(['gone'], 'amore');
  return next;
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
  testWidgets('"By meaning" appears after 300 ms idle, below the keyword '
      'results, without them and without highlights', (tester) async {
    final ai = FakeAi(ids: [porto, lisbon]);
    await openSearch(tester, ai: ai);
    await tester.enterText(searchField, ' mare ');
    await tester.pump();
    // Keyword results are there at once, the model is not asked yet.
    expectCards([lisbon, home]);
    await tester.pump(const Duration(milliseconds: 299));
    expect(ai.calls, isEmpty);
    expect(byMeaning, findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(ai.calls.single.query, 'mare');
    expect(ai.calls.single.exclude, {lisbon.id, home.id});
    expectCards([lisbon, porto, home]);
    expect(top(tester, byMeaning), greaterThan(top(tester, card(lisbon))));
    expect(top(tester, card(porto)), greaterThan(top(tester, byMeaning)));
    expect(highlighted(tester), isNotEmpty);
    expect(
      tester.widget<NoteCard>(
        find.ancestor(of: card(porto), matching: find.byType(NoteCard)),
      ),
      isA<NoteCard>()
          .having((c) => c.highlightQuery, 'highlightQuery', isNull)
          .having((c) => c.showDate, 'showDate', isTrue),
    );
    // Leaving search drops the section.
    await tap(tester, find.byTooltip('Close search'));
    expect(byMeaning, findsNothing);
  });

  testWidgets('only the last pause of the typing is searched', (tester) async {
    final ai = FakeAi(ids: []);
    await openSearch(tester, ai: ai);
    for (final q in ['ca', 'cas', 'casa']) {
      await tester.enterText(searchField, q);
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pump(debounce);
    expect(ai.calls.map((c) => c.query), ['casa']);
    // Nothing to show: no header.
    expect(byMeaning, findsNothing);
  });

  testWidgets('a query of one character is not searched by meaning', (
    tester,
  ) async {
    final ai = FakeAi(ids: [porto]);
    await openSearch(tester, ai: ai);
    await typeAndWait(tester, ' m ');
    expect(ai.calls, isEmpty);
    expect(byMeaning, findsNothing);
  });

  testWidgets('without the model there is no section; it comes with a partial '
      'index and goes when the model does', (tester) async {
    final ai = FakeAi(
      ids: [porto],
      initial: const AiStatus(AiPhase.needsDownload),
    );
    await openSearch(tester, ai: ai);
    await typeAndWait(tester, 'mare');
    expect(ai.calls, isEmpty);
    expect(byMeaning, findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await emit(tester, ai, const AiStatus(AiPhase.indexing, total: 3));
    expect(ai.calls, isEmpty);
    await emit(
      tester,
      ai,
      const AiStatus(AiPhase.indexing, indexed: 1, total: 3),
    );
    expect(ai.calls, hasLength(1));
    expect(byMeaning, findsOneWidget);
    // Progress alone does not search again.
    await emit(tester, ai, const AiStatus(AiPhase.ready, indexed: 3, total: 3));
    expect(ai.calls, hasLength(1));
    await emit(tester, ai, const AiStatus(AiPhase.off));
    expect(byMeaning, findsNothing);
    expect(card(porto), findsNothing);
  });

  testWidgets('"No notes match." waits for the "By meaning" answer', (
    tester,
  ) async {
    final ai = FakeAi();
    await openSearch(tester, ai: ai);
    final none = find.text('No notes match.');
    await tester.enterText(searchField, 'zz');
    await tester.pump();
    // Neither during the pause in typing nor while the model works.
    expect(none, findsNothing);
    await tester.pump(debounce);
    await tester.pumpAndSettle();
    expect(ai.calls, hasLength(1));
    expect(none, findsNothing);
    ai.calls.single.answer.complete([]);
    await tester.pumpAndSettle();
    expect(none, findsOneWidget);

    // A new query waits again, and its answer replaces the message.
    await tester.enterText(searchField, 'zzz');
    await tester.pump();
    expect(none, findsNothing);
    await tester.pump(debounce);
    await tester.pumpAndSettle();
    ai.calls.last.answer.complete([porto.id]);
    await tester.pumpAndSettle();
    expect(none, findsNothing);
    expectCards([porto]);
  });

  testWidgets('without the model "No notes match." shows at once', (
    tester,
  ) async {
    await openSearch(
      tester,
      ai: FakeAi(initial: const AiStatus(AiPhase.needsDownload)),
    );
    await tester.enterText(searchField, 'zz');
    await tester.pump();
    expect(find.text('No notes match.'), findsOneWidget);
  });

  testWidgets('an older answer that arrives late is ignored', (tester) async {
    final ai = FakeAi();
    await openSearch(tester, ai: ai);
    await typeAndWait(tester, 'mare');
    await typeAndWait(tester, 'casa');
    expectCards([home]);
    ai.calls[1].answer.complete([lisbon.id]);
    await tester.pumpAndSettle();
    expectCards([home, lisbon]);
    ai.calls[0].answer.complete([porto.id]);
    await tester.pumpAndSettle();
    expectCards([home, lisbon]);
  });

  testWidgets('the filters apply to the "By meaning" results', (tester) async {
    final ai = FakeAi(ids: [porto, home, lisbon]);
    await openSearch(tester, ai: ai, tag: tagged);
    await typeAndWait(tester, 'zz');
    expectCards([lisbon, porto, home]);
    // By similarity, not by date.
    expect(top(tester, card(porto)), lessThan(top(tester, card(home))));
    expect(find.text('No notes match.'), findsNothing);
    await tapChip(tester, yearChip(2025));
    expectCards([lisbon, porto]);
    expect(ai.calls.last.passesFilters(home.id), isFalse);
    await tapChip(tester, tagChip('salute'));
    await tapChip(tester, favoritesChip);
    expectCards([lisbon]);
    expect(ai.calls.last.passesFilters(porto.id), isFalse);
  });

  testWidgets('a "By meaning" card can be selected', (tester) async {
    final ai = FakeAi(ids: [porto]);
    await openSearch(tester, ai: ai);
    await typeAndWait(tester, 'zz');
    await tester.longPress(card(porto));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(card(porto), findsOneWidget);
  });

  testWidgets('tag chips list the tags in use, themes then personal by name', (
    tester,
  ) async {
    late Organizer organizer;
    await openSearch(tester, tag: (o) => organizer = tagged(o));
    final [zaino, barche, unused] = organizer.personalTags;
    final keys = ['lavoro', 'salute', barche.id, zaino.id];
    for (final key in keys) {
      expect(tagChip(key), findsOneWidget, reason: key);
    }
    for (final key in ['sonno', 'amore', 'famiglia', unused.id]) {
      expect(tagChip(key), findsNothing, reason: key);
    }
    final dx = [for (final k in keys) tester.getTopLeft(tagChip(k)).dx];
    expect(dx, [...dx]..sort());
  });

  testWidgets('one tag chip at a time, alone or with the other filters', (
    tester,
  ) async {
    late Organizer organizer;
    final trips = await openSearch(tester, tag: (o) => organizer = tagged(o));
    final zaino = organizer.personalTags.first.id;
    // Alone, with nothing typed: the notes with the tag, dated.
    await tapChip(tester, tagChip('salute'));
    expectCards([lisbon, porto]);
    expect(datedCards, findsNWidgets(2));
    await tapChip(tester, albumChip(trips));
    expectCards([porto]);
    // Another tag replaces the first.
    await tapChip(tester, tagChip(zaino));
    expectCards([home]);
    expect(tester.widget<FilterChip>(tagChip('salute')).selected, isFalse);
    await type(tester, 'rain');
    expectCards([]);
    await tapChip(tester, tagChip(zaino));
    expectCards([porto]);
  });
}
