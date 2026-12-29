import 'dart:async';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/ai/ai_service.dart';
import 'package:nikki/ai/model_manager.dart';
import 'package:nikki/ai/model_spec.dart';
import 'package:nikki/l10n/app_localizations.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/ui/preferences.dart';
import 'package:nikki/ui/services.dart';
import 'package:nikki/ui/theme_names.dart';
import 'package:nikki/ui/widgets/ai_settings_section.dart';

import 'flow_helpers.dart';

class FakeAi extends Fake implements AiService {
  FakeAi([this._current = const AiStatus(AiPhase.off)]);

  final _status = StreamController<AiStatus>.broadcast();
  AiStatus _current;
  final calls = <String>[];

  @override
  bool wifiOnly = true;

  @override
  AiStatus get current => _current;

  @override
  Stream<AiStatus> get status => _status.stream;

  void emit(AiStatus s) {
    _current = s;
    _status.add(s);
  }

  @override
  Future<void> enable({required bool wifiOnly}) async =>
      calls.add('enable wifiOnly=$wifiOnly');

  @override
  Future<void> disable({required bool deleteModel}) async =>
      calls.add('disable deleteModel=$deleteModel');

  @override
  Future<void> retry() async => calls.add('retry');

  @override
  void pauseIndexing() => calls.add('pause');

  @override
  void resumeIndexing() => calls.add('resume');
}

Future<TestApp> openSection(
  WidgetTester tester,
  FakeAi ai, {
  DisplayPrefs prefs = englishPrefs,
  Future<void> Function()? onChangeQueued,
  Future<void> Function(AppServices)? prepare,
}) async {
  final app = await startUnlocked(
    tester,
    prefs: prefs,
    onChangeQueued: onChangeQueued,
    prepare: prepare,
    overrides: [aiServiceProvider.overrideWithValue(ai)],
  );
  final italian = prefs.language == AppLanguage.italian;
  await tester.tap(find.byTooltip(italian ? 'Impostazioni' : 'Settings'));
  await pumpUntilFound(tester, find.text(italian ? 'I miei tag' : 'My tags'));
  await tester.pumpAndSettle();
  return app;
}

final smartSwitch = find.byKey(const ValueKey('smart-search-switch'));
final deleteModel = find.text('Delete model and index');

bool switchValue(WidgetTester tester) =>
    tester.widget<SwitchListTile>(smartSwitch).value;

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openTags(WidgetTester tester) =>
    tapVisible(tester, find.text('My tags'));

final tagField = find.byKey(const ValueKey('tag-name'));

/// The Save button of the tag dialog.
final saveTag = find.widgetWithText(TextButton, 'Save');

Future<void> typeTag(WidgetTester tester, String name) async {
  await tester.enterText(tagField, name);
  await tester.pumpAndSettle();
}

bool canSaveTag(WidgetTester tester) =>
    tester.widget<TextButton>(saveTag).onPressed != null;

List<String> tagNames(TestApp app) => [
  for (final t in app.services.organizer.current.personalTags) t.name,
];

Future<void> saveAndSettle(WidgetTester tester) async {
  await tester.tap(saveTag);
  await settleIo(tester);
  await tester.pumpAndSettle();
}

void main() {
  test('every theme has its own name in both languages', () {
    for (final (code, names) in [
      ('en', 'Work,Health,Family,Personal growth,Sleep,Friendship,Love,Stress'),
      (
        'it',
        'Lavoro,Salute,Famiglia,Crescita personale,Sonno,Amicizia,Amore,'
            'Stress',
      ),
    ]) {
      final l = lookupAppLocalizations(Locale(code));
      expect([
        for (final t in ThemeTag.values) themeDisplayName(l, t),
      ], names.split(','));
    }
  });

  testWidgets('off: the switch is off and there is no status', (tester) async {
    await openSection(tester, FakeAi());
    expect(switchValue(tester), isFalse);
    expect(find.byKey(const ValueKey('ai-status')), findsNothing);
    expect(deleteModel, findsNothing);
  });

  testWidgets('off with model files left: they can still be deleted', (
    tester,
  ) async {
    final ai = FakeAi();
    await openSection(
      tester,
      ai,
      prepare: (s) => s.modelManager.modelDir.create(recursive: true),
    );
    expect(deleteModel, findsOneWidget);
  });

  testWidgets('each phase renders its status and actions', (tester) async {
    final ai = FakeAi();
    await openSection(tester, ai);

    Future<void> show(AiStatus s) async {
      ai.emit(s);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    await show(const AiStatus(AiPhase.needsDownload));
    expect(switchValue(tester), isTrue);
    expect(find.text('The model is not downloaded yet.'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(deleteModel, findsOneWidget);

    await show(const AiStatus(AiPhase.downloading, downloadProgress: 0.424));
    expect(find.text('Downloading 42%'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.424,
    );

    await show(const AiStatus(AiPhase.downloading));
    expect(find.text('Checking the download…'), findsOneWidget);

    await show(const AiStatus(AiPhase.indexing));
    expect(find.text('Getting ready…'), findsOneWidget);

    await show(const AiStatus(AiPhase.indexing, indexed: 3, total: 10));
    expect(find.text('Indexing 3 of 10'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);

    await show(const AiStatus(AiPhase.paused, indexed: 3, total: 10));
    expect(find.text('Paused at 3 of 10'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Pause'), findsNothing);

    await show(const AiStatus(AiPhase.paused));
    expect(find.text('Paused'), findsOneWidget);

    await show(const AiStatus(AiPhase.ready, indexed: 10, total: 10));
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);

    await show(const AiStatus(AiPhase.off));
    expect(switchValue(tester), isFalse);
    expect(find.byKey(const ValueKey('ai-status')), findsNothing);
  });

  testWidgets('each error kind has its message and can be retried', (
    tester,
  ) async {
    final ai = FakeAi(const AiStatus(AiPhase.needsDownload));
    await openSection(tester, ai);

    for (final (kind, start) in [
      (ModelError.noWifi, 'No Wi-Fi.'),
      (ModelError.network, 'The download failed.'),
      (ModelError.corrupt, 'The downloaded file was damaged.'),
      (ModelError.storage, "Couldn't save the model."),
      (AiError.model, "Smart search couldn't run"),
      ('something else', 'Something went wrong.'),
    ]) {
      ai.emit(AiStatus(AiPhase.error, errorKind: kind));
      await tester.pumpAndSettle();
      expect(find.textContaining(start), findsOneWidget, reason: kind);
    }

    await tapVisible(tester, find.text('Retry'));
    expect(ai.calls, ['retry']);
  });

  testWidgets('pause and resume', (tester) async {
    final ai = FakeAi(const AiStatus(AiPhase.indexing, indexed: 1, total: 2));
    await openSection(tester, ai);
    await tapVisible(tester, find.text('Pause'));
    ai.emit(const AiStatus(AiPhase.paused, indexed: 1, total: 2));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Resume'));
    expect(ai.calls, ['pause', 'resume']);
  });

  testWidgets('turning on explains, then enables with the Wi-Fi choice', (
    tester,
  ) async {
    final ai = FakeAi();
    await openSection(tester, ai);
    await tapVisible(tester, smartSwitch);

    // The size of the real model's files.
    expect(find.textContaining('about 210 MB'), findsOneWidget);
    expect(find.textContaining('never leave'), findsOneWidget);
    final wifi = find.widgetWithText(SwitchListTile, 'Download on Wi-Fi only');
    expect(tester.widget<SwitchListTile>(wifi).value, isTrue);

    await tapVisible(tester, find.text('Cancel'));
    expect(ai.calls, isEmpty);

    await tapVisible(tester, smartSwitch);
    await tapVisible(tester, wifi);
    await tapVisible(tester, find.text('Turn on'));
    expect(ai.calls, ['enable wifiOnly=false']);
  });

  testWidgets('a missing model can be downloaded from the status', (
    tester,
  ) async {
    final ai = FakeAi(const AiStatus(AiPhase.needsDownload))..wifiOnly = false;
    await openSection(tester, ai);
    await tapVisible(tester, find.text('Download'));
    await tapVisible(tester, find.text('Turn on'));
    expect(ai.calls, ['enable wifiOnly=false']);
  });

  test('the shown size is rounded up to the next 10 MB', () {
    ModelSpec spec(int bytes) => ModelSpec(
      id: 'x-v1',
      dims: 1,
      files: [
        ModelFile(name: 'a', url: 'https://x/a', size: bytes, sha256: ''),
      ],
    );
    expect(modelSizeMegabytes(spec(200000000)), 200);
    expect(modelSizeMegabytes(spec(200000001)), 210);
    expect(modelSizeMegabytes(embeddingGemma2Q4), 210);
  });

  testWidgets('turning off keeps the model', (tester) async {
    final ai = FakeAi(const AiStatus(AiPhase.ready));
    await openSection(tester, ai);
    await tapVisible(tester, smartSwitch);
    expect(ai.calls, ['disable deleteModel=false']);
  });

  testWidgets('deleting the model asks first', (tester) async {
    final ai = FakeAi(const AiStatus(AiPhase.ready));
    await openSection(tester, ai);

    await tapVisible(tester, deleteModel);
    expect(find.textContaining('Your notes and tags stay'), findsOneWidget);
    await tapVisible(tester, find.text('Cancel'));
    expect(ai.calls, isEmpty);

    await tapVisible(tester, deleteModel);
    await tapVisible(tester, find.widgetWithText(TextButton, 'Delete'));
    expect(ai.calls, ['disable deleteModel=true']);
  });

  testWidgets('tags are created, renamed and deleted, and backed up', (
    tester,
  ) async {
    var queued = 0;
    final app = await openSection(
      tester,
      FakeAi(),
      onChangeQueued: () async => queued++,
    );
    await openTags(tester);
    expect(find.textContaining('No tags yet'), findsOneWidget);

    await tapVisible(tester, find.text('New tag'));
    await typeTag(tester, '  Garden  ');
    await saveAndSettle(tester);
    expect(tagNames(app), ['Garden']);
    expect(queued, 1);

    await tapVisible(tester, find.byTooltip('Rename tag Garden'));
    // Its own name, in another case, is not a clash.
    await typeTag(tester, 'GARDEN');
    expect(canSaveTag(tester), isTrue);
    await typeTag(tester, 'Allotment');
    await saveAndSettle(tester);
    expect(tagNames(app), ['Allotment']);
    expect(queued, 2);

    await tapVisible(tester, find.byTooltip('Delete tag Allotment'));
    expect(find.textContaining('Notes are not deleted'), findsOneWidget);
    await tapVisible(tester, find.text('Cancel'));
    expect(tagNames(app), ['Allotment']);

    await tapVisible(tester, find.byTooltip('Delete tag Allotment'));
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await settleIo(tester);
    await tester.pumpAndSettle();
    expect(tagNames(app), isEmpty);
    expect(queued, 3);
    cancelQueuedBackup(app);
  });

  testWidgets('invalid tag names cannot be saved and say why', (tester) async {
    final app = await openSection(
      tester,
      FakeAi(),
      prepare: (s) async {
        await s.organizer.update((o) => o.addPersonalTag(name: 'Garden'));
      },
    );
    await openTags(tester);
    await tapVisible(tester, find.text('New tag'));

    expect(canSaveTag(tester), isFalse);
    await typeTag(tester, '   ');
    expect(canSaveTag(tester), isFalse);

    await typeTag(tester, ' gARDEN ');
    expect(canSaveTag(tester), isFalse);
    expect(find.text('You already have a tag with this name.'), findsOneWidget);

    // Theme names of both languages, whatever the UI language.
    for (final name in ['work', 'Lavoro', 'CRESCITA PERSONALE', ' Love ']) {
      await typeTag(tester, name);
      expect(canSaveTag(tester), isFalse, reason: name);
      expect(find.text('This is already the name of a theme.'), findsOneWidget);
    }

    await typeTag(tester, 'a' * 30);
    expect(canSaveTag(tester), isTrue);
    expect(find.text('30/30'), findsOneWidget);
    // Longer text is not accepted.
    await typeTag(tester, 'b' * 31);
    expect(tester.widget<TextField>(tagField).controller!.text, 'a' * 30);

    // The keyboard's done key does not bypass the checks.
    await typeTag(tester, 'Work');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tagField, findsOneWidget);
    expect(tagNames(app), ['Garden']);
  });

  testWidgets('the reason a name cannot be saved is shown whole at text '
      'scale 2 on a 360dp phone', (tester) async {
    await openSection(
      tester,
      FakeAi(),
      prefs: const DisplayPrefs(language: AppLanguage.italian),
      prepare: (s) async {
        await s.organizer.update((o) => o.addPersonalTag(name: 'Orto'));
      },
    );
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('I miei tag'));
    await tapVisible(tester, find.text('Nuovo tag'));
    await typeTag(tester, 'orto');
    final error = find.text('Hai già un tag con questo nome.');
    expect(
      tester.renderObject<RenderParagraph>(error).didExceedMaxLines,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tags route is closed by locking', (tester) async {
    final app = await openSection(tester, FakeAi());
    await openTags(tester);
    await tapVisible(tester, find.text('New tag'));
    app.container.read(lockProvider.notifier).lock();
    await tester.pumpAndSettle();
    expect(tagField, findsNothing);
    expect(find.text('New tag'), findsNothing);
  });

  testWidgets('Italian strings', (tester) async {
    await openSection(
      tester,
      FakeAi(const AiStatus(AiPhase.indexing, indexed: 3, total: 10)),
      prefs: const DisplayPrefs(language: AppLanguage.italian),
    );
    expect(find.text('Ricerca intelligente e tag'), findsOneWidget);
    expect(find.text('Indicizzazione 3 di 10'), findsOneWidget);
    expect(find.text('Elimina modello e indice'), findsOneWidget);
  });
}
