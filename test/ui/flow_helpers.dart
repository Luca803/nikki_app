import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/app.dart';
import 'package:nikki/backup/backup_backend.dart';
import 'package:nikki/crypto/kdf.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/ui/preferences.dart';
import 'package:nikki/ui/services.dart';

const testKdf = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 1);

/// A running test app plus its services.
class TestApp {
  TestApp(this.services, this.container, this.root);

  final AppServices services;
  final ProviderContainer container;
  final Directory root;
}

/// The display preferences tests start with: English UI, so finders match
/// the English text whatever the test machine's language.
const englishPrefs = DisplayPrefs(language: AppLanguage.english);

/// Creates in-memory services on a fresh temp directory. [prepare] runs with
/// real async (for Argon2 and file IO) before the app is built.
Future<TestApp> startApp(
  WidgetTester tester, {
  DisplayPrefs prefs = englishPrefs,
  Future<BackupBackend?> Function()? openBackend,
  Future<void> Function(AppServices services)? prepare,
  AppServices Function(AppServices services)? wrapServices,
  DateTime Function() now = DateTime.now,
  String? serverFingerprint,
  Future<void> Function()? onChangeQueued,
  List<Override> overrides = const [],
}) async {
  // A tall phone-sized screen, so whole steps fit without scrolling.
  tester.view
    ..physicalSize = const Size(1440, 3000)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final setup = await tester.runAsync(() async {
    final root = await Directory.systemTemp.createTemp('nikki_ui_');
    final base = AppServices.inMemory(
      root: root,
      kdf: testKdf,
      openBackend: openBackend,
      serverFingerprint: serverFingerprint,
      onChangeQueued: onChangeQueued,
    );
    final services = wrapServices?.call(base) ?? base;
    await prepare?.call(services);
    final container = ProviderContainer(
      overrides: [
        appServicesProvider.overrideWithValue(services),
        initialDisplayPrefsProvider.overrideWithValue(prefs),
        ...overrides,
      ],
    );
    await container.read(lockProvider.notifier).refresh();
    return TestApp(services, container, root);
  });
  final app = setup!;
  addTearDown(() async {
    app.container.dispose();
    await tester.runAsync(() => app.root.delete(recursive: true));
  });
  await tester.pumpWidget(
    NikkiApp(
      container: app.container,
      router: buildRouter(app.container),
      now: now,
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

/// Cancels the debounced backup run that saving a server queues, so its
/// timer does not outlive the test.
void cancelQueuedBackup(TestApp app) => app.services.scheduler.dispose();

/// Lets real async work (isolates, file IO) progress and pumps frames until
/// [finder] matches something.
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxTries = 300,
}) async {
  for (var i = 0; i < maxTries; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    if (finder.evaluate().isNotEmpty) {
      await tester.pump();
      return;
    }
  }
  throw TestFailure('Timed out waiting for $finder');
}

Future<void> enterPin(WidgetTester tester, String pin) async {
  for (final d in pin.split('')) {
    await tester.tap(find.byKey(ValueKey('pin-key-$d')));
    await tester.pump();
  }
  await tester.tap(find.byKey(const ValueKey('pin-submit')));
  await tester.pump();
}

/// Waits until a PinPad with [title] is shown, then enters [pin].
Future<void> enterPinWhenAsked(
  WidgetTester tester,
  String title,
  String pin,
) async {
  await pumpUntilFound(tester, find.text(title));
  await enterPin(tester, pin);
}

Finder timeline() => find.byKey(const ValueKey('timeline'));

/// Scrolls the widget with [text] into view, then taps it.
Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
}

/// Starts the app unlocked (vault with PIN 1234) on the timeline, with
/// [notes] already saved. [prepare] runs after the vault is created.
Future<TestApp> startUnlocked(
  WidgetTester tester, {
  DisplayPrefs prefs = englishPrefs,
  List<Note> notes = const [],
  Future<BackupBackend?> Function()? openBackend,
  Future<void> Function(AppServices services)? prepare,
  DateTime Function() now = DateTime.now,
  String? serverFingerprint,
  Future<void> Function()? onChangeQueued,
  List<Override> overrides = const [],
}) async {
  final app = await startApp(
    tester,
    prefs: prefs,
    openBackend: openBackend,
    now: now,
    serverFingerprint: serverFingerprint,
    onChangeQueued: onChangeQueued,
    overrides: overrides,
    prepare: (s) async {
      await s.vault.create('123456');
      for (final n in notes) {
        await s.notes.save(n);
      }
      await prepare?.call(s);
    },
  );
  await tester.runAsync(
    () => app.container.read(lockProvider.notifier).markUnlocked(),
  );
  await tester.pumpAndSettle();
  return app;
}

/// Lets real async work (file IO, encryption) run for a while.
Future<void> settleIo(WidgetTester tester, {int rounds = 20}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

/// WCAG contrast ratio of [a] against [b] (opaque colors).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

/// The color [text] (a [Text] finder) is painted in.
Color paintedTextColor(WidgetTester tester, Finder text) =>
    tester.renderObject<RenderParagraph>(text).text.style!.color!;
