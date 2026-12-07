import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:nikki/ui/services.dart';
import 'package:nikki/vault/vault_service.dart';

import 'flow_helpers.dart';

/// Creates a vault with PIN 1234 and one note, then locks it.
Future<void> Function(AppServices) lockedVault(List<String> sink) => (s) async {
  sink.addAll(await s.vault.create('123456'));
  await s.notes.save(Note.create().copyWith(title: 'Secret note'));
  s.vault.lock();
  s.notes.clear();
};

void main() {
  testWidgets('locked app shows lock; correct pin -> timeline; '
      'wrong pin shows error', (tester) async {
    final app = await startApp(tester, prepare: lockedVault([]));
    expect(app.container.read(lockProvider), LockState.locked);
    expect(find.text('Enter your PIN'), findsOneWidget);
    expect(find.text('Forgot PIN?'), findsOneWidget);

    await enterPin(tester, '999999');
    await pumpUntilFound(tester, find.text('Wrong PIN. Try again.'));
    expect(timeline(), findsNothing);

    await enterPin(tester, '123456');
    await pumpUntilFound(tester, timeline());
    expect(find.text('Secret note'), findsOneWidget);
  });

  testWidgets('5 wrong pins show countdown and disable the pad', (
    tester,
  ) async {
    await startApp(tester, prepare: lockedVault([]));
    for (var i = 0; i < 4; i++) {
      await enterPin(tester, '000000');
      await pumpUntilFound(tester, find.text('Wrong PIN. Try again.'));
      await tester.pumpAndSettle();
    }
    await enterPin(tester, '000000');
    await pumpUntilFound(tester, find.textContaining('Try again in'));
    expect(find.textContaining(RegExp(r'Try again in 00:(30|29)')), findsOne);

    final key = tester.widget<TextButton>(
      find.byKey(const ValueKey('pin-key-1')),
    );
    expect(key.onPressed, isNull);
    final submit = tester.widget<IconButton>(
      find.byKey(const ValueKey('pin-submit')),
    );
    expect(submit.onPressed, isNull);

    // The countdown ticks.
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Try again in'), findsOneWidget);
  });

  testWidgets('forgot pin -> recover with phrase -> new pin -> timeline', (
    tester,
  ) async {
    final words = <String>[];
    final app = await startApp(tester, prepare: lockedVault(words));

    await tester.tap(find.text('Forgot PIN?'));
    await tester.pumpAndSettle();
    final phraseField = find.byKey(const ValueKey('phrase-input'));
    expect(phraseField, findsOneWidget);

    // Specific errors for malformed phrases.
    final unknown = [...words]..[3] = 'notaword';
    await tester.enterText(phraseField, unknown.join(' '));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text("'notaword' is not a recovery word."), findsOneWidget);

    await tester.enterText(phraseField, words.join(' ').toUpperCase());
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await enterPinWhenAsked(tester, 'Choose a new PIN', '555555');
    await enterPinWhenAsked(tester, 'Confirm your new PIN', '555555');

    await pumpUntilFound(tester, timeline());
    expect(find.text('Secret note'), findsOneWidget);

    // The new PIN now opens the vault.
    final result = await tester.runAsync(() async {
      app.services.vault.lock();
      return app.services.vault.unlock('555555');
    });
    expect(result, isA<Unlocked>());
  });

  testWidgets('recover reports a phrase from another diary', (tester) async {
    await startApp(tester, prepare: lockedVault([]));
    await tester.tap(find.text('Forgot PIN?'));
    await tester.pumpAndSettle();
    const other =
        'abandon abandon abandon abandon abandon abandon abandon abandon '
        'abandon abandon abandon abandon abandon abandon abandon abandon '
        'abandon abandon abandon abandon abandon abandon abandon art';
    await tester.enterText(find.byKey(const ValueKey('phrase-input')), other);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await enterPinWhenAsked(tester, 'Choose a new PIN', '555555');
    await enterPinWhenAsked(tester, 'Confirm your new PIN', '555555');
    await pumpUntilFound(
      tester,
      find.text('This phrase does not match this diary.'),
    );
    expect(timeline(), findsNothing);
  });
  testWidgets('lock() while unlocked returns to /lock and empties notes', (
    tester,
  ) async {
    final app = await startApp(
      tester,
      prepare: (s) async {
        await s.vault.create('123456');
        await s.notes.save(Note.create().copyWith(title: 'Secret note'));
      },
    );
    await tester.runAsync(
      () => app.container.read(lockProvider.notifier).markUnlocked(),
    );
    await tester.pumpAndSettle();
    expect(find.text('Secret note'), findsOneWidget);

    app.container.read(lockProvider.notifier).lock();
    await tester.pumpAndSettle();
    expect(find.text('Enter your PIN'), findsOneWidget);
    expect(find.text('Secret note'), findsNothing);
    expect(app.container.read(lockProvider), LockState.locked);
    final notes = await tester.runAsync(
      () => app.container.read(notesProvider.future),
    );
    expect(notes, isEmpty);
  });

  testWidgets('a lost device secret points to the recovery phrase and '
      'counts no failure', (tester) async {
    final app = await startApp(
      tester,
      prepare: (s) async {
        await lockedVault([])(s);
        await s.secrets.delete('nikki.device_secret');
      },
    );
    await enterPin(tester, '123456');
    await pumpUntilFound(
      tester,
      find.text('This device lost its key. Use your recovery phrase.'),
    );
    expect(find.text('Wrong PIN. Try again.'), findsNothing);
    final failures = await tester.runAsync(
      () => app.services.secrets.read('nikki.pin_failures'),
    );
    expect(failures, isNull);

    await tester.tap(find.text('Use recovery phrase'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('phrase-input')), findsOneWidget);
  });
}
