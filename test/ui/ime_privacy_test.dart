import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nikki/app.dart';
import 'package:nikki/ui/widgets/phrase_entry.dart';
import 'package:nikki/ui/widgets/sftp_form.dart';

import 'flow_helpers.dart';

/// The keyboard must not learn or suggest from these fields.
void expectPrivate(TextField f) {
  expect(f.enableIMEPersonalizedLearning, isFalse);
  expect(f.autocorrect, isFalse);
  expect(f.enableSuggestions, isFalse);
}

TextField fieldIn(WidgetTester tester, Key key) => tester.widget<TextField>(
  find.descendant(
    of: find.byKey(key),
    matching: find.byType(TextField),
    matchRoot: true,
  ),
);

void main() {
  testWidgets('recovery phrase input', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        home: Scaffold(body: PhraseEntry(onSubmit: (_) {})),
      ),
    );
    expectPrivate(fieldIn(tester, const ValueKey('phrase-input')));
  });

  testWidgets('sftp password', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        home: Scaffold(
          body: SingleChildScrollView(child: SftpForm(onSubmit: (_) {})),
        ),
      ),
    );
    expectPrivate(fieldIn(tester, const ValueKey('sftp-password')));
  });

  testWidgets('setup confirm-word fields', (tester) async {
    await startApp(tester);
    await tester.tap(find.text('Create new diary'));
    await tester.pumpAndSettle();
    await enterPinWhenAsked(tester, 'Choose a PIN', '123456');
    await enterPinWhenAsked(tester, 'Confirm your PIN', '123456');
    await pumpUntilFound(tester, find.text('I wrote them down'));
    await tapText(tester, 'I wrote them down');
    await tester.pumpAndSettle();
    final fields = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('confirm-word-'),
    );
    expect(fields, findsNWidgets(3));
    for (final e in fields.evaluate()) {
      expectPrivate(e.widget as TextField);
    }
  });
}
