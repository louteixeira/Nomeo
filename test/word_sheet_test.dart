import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomeo/glossary.dart';
import 'package:nomeo/ui/word_sheet.dart';

void main() {
  Future<void> card(
    WidgetTester tester, {
    Translation? translation,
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

  testWidgets('shows the translation under the word, without a tag', (
    tester,
  ) async {
    await card(tester, translation: const Translation('rolo'));
    expect(find.text('rolo'), findsOneWidget);
    expect(find.text('EN'), findsNothing);
    expect(find.text('Look up'), findsNothing);
  });

  testWidgets('marks an English stand-in and offers Look up', (tester) async {
    var looked = 0;
    await card(
      tester,
      translation: const Translation('toilet paper roll', english: true),
      onLookUp: () => looked++,
    );
    expect(find.text('EN'), findsOneWidget);
    expect(find.text('toilet paper roll'), findsOneWidget);
    await tester.tap(find.text('Look up'));
    expect(looked, 1);
  });

  testWidgets('nothing known: only Look up', (tester) async {
    await card(tester, onLookUp: () {});
    expect(find.text('Look up'), findsOneWidget);
    expect(find.text('EN'), findsNothing);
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
