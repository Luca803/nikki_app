import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ui/theme.dart';

void main() {
  testWidgets('dark theme uses Nikki background', (tester) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: Builder(
          builder: (context) {
            captured = context;
            return const Scaffold();
          },
        ),
      ),
    );
    final theme = Theme.of(captured);
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.surface, NikkiColors.background);
  });
}
