import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomeo/ui/word_sheet.dart';

void main() {
  Future<void> card(
    WidgetTester tester, {
    String? translation,
    VoidCallback? onLookUp,
    bool translating = false,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: WordSheet(
            name: 'Toilettenpapierrolle',
            translation: translation,
            translating: translating,
            onLookUp: onLookUp,
            onSpeak: () {},
            onClose: () {},
          ),
        ),
      ),
    ),
  );

  testWidgets('shows the translation under the word', (
    tester,
  ) async {
    await card(tester, translation: 'rouleau');
    expect(find.text('rouleau'), findsOneWidget);
    expect(find.text('Look up'), findsNothing);
  });

  testWidgets('no translation: only Look up', (tester) async {
    var looked = 0;
    await card(tester, onLookUp: () => looked++);
    await tester.tap(find.text('Look up'));
    expect(looked, 1);
  });

  testWidgets('while the second scan runs: a quiet placeholder, no Look up', (
    tester,
  ) async {
    await card(tester, translating: true);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Translating',
      ),
      findsOneWidget,
    );
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Look up'), findsNothing);
    expect(find.text('Save word'), findsOneWidget);
  });
}
