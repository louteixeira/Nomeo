import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:nomeo/engine/mirage_result.dart';
import 'package:nomeo/languages.dart';
import 'package:nomeo/speech.dart';
import 'package:nomeo/ui/theme.dart';
import 'package:nomeo/ui/words_screen.dart';
import 'package:nomeo/words/word_store.dart';

/// Says nothing: the platform's voices aren't there in tests.
class _Quiet extends Speech {
  @override
  Future<void> say(String text, Language language) async {}
}

void main() {
  late Directory dir;
  final german = languages.firstWhere((l) => l.code == 'de');

  setUp(() async => dir = await Directory.systemTemp.createTemp('words'));
  tearDown(() => dir.delete(recursive: true));

  Future<WordStore> store(WidgetTester tester, List<(String, String)> words) =>
      tester
          .runAsync(() async {
            final s = await WordStore.open(dir);
            final jpeg = img.encodeJpg(img.Image(width: 40, height: 30));
            for (final (language, name) in words) {
              await s.save(
                language: language,
                photo: 'p',
                jpeg: jpeg,
                object: MirageObject(
                  name: name,
                  box: const Rect.fromLTRB(0, 0, 1, 1),
                  outline: const [],
                  score: 1,
                ),
                sceneObjects: const [],
              );
            }
            return s;
          })
          .then((s) => s!);

  Future<void> open(WidgetTester tester, WordStore s) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: Lume.theme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    WordsScreen(store: s, language: german, mainCode: 'en', speech: _Quiet()),
              ),
            ),
            child: const Text('camera'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('camera'));
    await tester.pumpAndSettle();
  }

  testWidgets('My words counts the current language only', (tester) async {
    final s = await store(tester, [
      ('de', 'Katze'),
      ('de', 'Sofa'),
      ('fr', 'chat'),
    ]);
    await open(tester, s);
    expect(find.text('My words'), findsOneWidget);
    expect(find.text('2 words · Deutsch'), findsOneWidget);
    expect(find.text('chat'), findsNothing);
  });

  testWidgets('an empty My words leads back to the camera', (tester) async {
    final s = await store(tester, [('fr', 'chat')]);
    await open(tester, s);
    expect(find.text('0 words · Deutsch'), findsOneWidget);
    expect(find.text('No words yet'), findsOneWidget);
    await tester.tap(find.text('Back to the camera'));
    await tester.pumpAndSettle();
    expect(find.text('camera'), findsOneWidget);
    expect(find.byType(WordsScreen), findsNothing);
  });

  testWidgets('delete asks "Delete Katze?" with Keep and Delete', (
    tester,
  ) async {
    final s = await store(tester, [('de', 'Katze')]);
    await open(tester, s);
    await tester.tap(find.text('Katze'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Delete Katze?', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.text('Keep'));
    await tester.pumpAndSettle();
    expect(s.cards('de'), hasLength(1));

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    // The store writes and deletes real files.
    for (
      var i = 0;
      i < 20 && find.byType(WordScreen).evaluate().isNotEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(s.cards('de'), isEmpty);
    expect(find.text('No words yet'), findsOneWidget);
  });
}
