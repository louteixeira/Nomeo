import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:nomeo/languages.dart';
import 'package:nomeo/speech.dart';
import 'package:nomeo/ui/cut_out.dart';
import 'package:nomeo/ui/label_overlay.dart';
import 'package:nomeo/ui/object_in_photo.dart';
import 'package:nomeo/ui/review_screen.dart';
import 'package:nomeo/ui/theme.dart';
import 'package:nomeo/ui/words_screen.dart';
import 'package:nomeo/words/word_store.dart';

/// Writes down what it is asked to say.
class _Voice extends Speech {
  final said = <String>[];
  int stops = 0;

  /// The phone has no voices.
  bool broken = false;

  @override
  Future<void> say(String text, Language language) async {
    if (broken) throw Exception('no voice');
    said.add('${language.code}:$text');
  }

  @override
  Future<void> stop() async {
    stops++;
    if (broken) throw Exception('no voice');
  }
}

void main() {
  late Directory dir;
  late _Voice voice;
  final german = languages.firstWhere((l) => l.code == 'de');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('review');
    voice = _Voice();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Words W0, W1… in German, all new, W0 first; each in a photo of its own.
  Future<WordStore> store(
    WidgetTester tester,
    int count, {
    bool photos = true,
    Map<String, Object?>? translation = const {'text': 'thing', 'language': 'en'},
    Map<String, Object?> Function(int i)? card,
  }) async {
    final png = img.encodePng(img.Image(width: 60, height: 80));
    final cards = <Map<String, Object?>>[], scenes = <Map<String, Object?>>[];
    for (var i = 0; i < count; i++) {
      final at = DateTime(2026, 1, 1, 0, i).toIso8601String();
      File('${dir.path}/w$i.png').writeAsBytesSync(png);
      cards.add({
        'language': 'de',
        'name': 'W$i',
        'added': at,
        'due': at,
        'box': 1,
        'translation': ?translation,
        'pictures': [
          {'file': 'w$i.png', 'photo': 'p$i', 'details': <String>[]},
        ],
        ...?card?.call(i),
      });
      if (!photos) continue;
      File('${dir.path}/s$i.jpg').writeAsBytesSync(png);
      scenes.add({
        'id': 'p$i-de',
        'language': 'de',
        'file': 's$i.jpg',
        'added': at,
        'objects': [
          {
            'name': 'W$i',
            'score': 1,
            'box': [0.3, 0.3, 0.7, 0.6],
          },
        ],
      });
    }
    File('${dir.path}/words.json')
        .writeAsStringSync(jsonEncode({'cards': cards, 'scenes': scenes}));
    return (await tester.runAsync(() async {
      // FileImage never finishes reading in a test: decode the pictures first.
      for (final f in dir.listSync().whereType<File>()) {
        if (f.path.endsWith('.json')) continue;
        final codec = await ui.instantiateImageCodec(await f.readAsBytes());
        final image = (await codec.getNextFrame()).image;
        imageCache.putIfAbsent(
          FileImage(File(f.path)),
          () => OneFrameImageStreamCompleter(
            SynchronousFuture(ImageInfo(image: image)),
          ),
        );
      }
      return WordStore.open(dir);
    }))!;
  }

  Future<void> open(WidgetTester tester, WordStore s) async {
    tester.view.physicalSize = const Size(393, 852) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: Lume.theme(),
        home: WordsScreen(
          store: s,
          language: german,
          mainCode: 'en',
          speech: voice,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Lets the store write until [text] shows.
  Future<void> until(WidgetTester tester, String text) async {
    for (var i = 0; i < 100 && find.text(text).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pumpAndSettle();
    }
    expect(find.text(text), findsOneWidget);
  }

  /// Taps [text] and waits for [then].
  Future<void> tap(WidgetTester tester, String text, {String? then}) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
    if (then != null) await until(tester, then);
  }

  /// What the sticker in the photo says.
  String sticker(WidgetTester tester) =>
      tester.widget<WordSticker>(find.byType(WordSticker)).name;

  WordCard word(WordStore s, String name) =>
      s.cards('de').singleWhere((c) => c.name == name);

  testWidgets('a session: recall, hear, rate, and the end', (tester) async {
    final s = await store(tester, 13);
    await open(tester, s);
    expect(find.text('13 words to review'), findsOneWidget);
    expect(sticker(tester), '?');

    await tap(tester, 'Review 10');
    expect(find.text('1 of 10'), findsOneWidget);
    expect(sticker(tester), '?');
    expect(find.text('W0'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('W0')), findsNothing);
    expect(voice.said, isEmpty);

    await tap(tester, 'Show the word');
    expect(sticker(tester), 'W0');
    expect(find.text('thing'), findsOneWidget);
    expect(find.text('Look up'), findsNothing);
    expect(voice.said, ['de:W0']);

    await tap(tester, 'Knew it', then: '2 of 10');
    expect(sticker(tester), '?');
    expect(word(s, 'W0').box, 2);
    await tap(tester, 'Show the word');
    await tap(tester, 'Missed it', then: '3 of 10');
    expect(word(s, 'W1').isNew, isFalse);

    for (var i = 3; i <= 10; i++) {
      await tap(tester, 'Show the word');
      await tap(
        tester,
        'Knew it',
        then: i < 10 ? '${i + 1} of 10' : 'You knew 9 of 10',
      );
    }
    expect(find.text('1 comes back tomorrow'), findsOneWidget);
    expect(sticker(tester), 'W1');
    await tester.tap(find.byTooltip('Say W1'));
    expect(voice.said.last, 'de:W1');
    expect(find.text('3 words are still waiting'), findsOneWidget);

    await tap(tester, 'Review 3 more');
    expect(find.text('1 of 3'), findsOneWidget);
    for (var i = 1; i <= 3; i++) {
      await tap(tester, 'Show the word');
      await tap(tester, 'Knew it', then: i < 3 ? '${i + 1} of 3' : 'Done');
    }
    // None missed, none left.
    expect(find.text('You knew 3 of 3'), findsOneWidget);
    expect(find.textContaining('tomorrow'), findsNothing);
    expect(find.textContaining('more'), findsNothing);
    await tap(tester, 'Done');
    expect(find.text('Nothing to review'), findsOneWidget);
    expect(find.text('1 word comes back tomorrow'), findsOneWidget);
  });

  testWidgets('leaving midway keeps the ratings, the rest stay due', (
    tester,
  ) async {
    final s = await store(tester, 3);
    await open(tester, s);
    await tap(tester, 'Review 3');
    await tap(tester, 'Show the word');
    await tap(tester, 'Missed it', then: '2 of 3');
    await tap(tester, 'Show the word');
    final stops = voice.stops;
    await tester.tap(find.byTooltip('Stop'));
    await tester.pumpAndSettle();
    expect(voice.stops, greaterThan(stops));
    expect(find.text('2 words to review'), findsOneWidget);
    final again = (await tester.runAsync(() => WordStore.open(dir)))!;
    expect([for (final c in again.due('de')) c.name], ['W1', 'W2']);
  });

  testWidgets('a double tap presses one button', (tester) async {
    final s = await store(tester, 2);
    await open(tester, s);
    await tap(tester, 'Review 2');
    final at = tester.getCenter(find.text('Show the word'));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 80));
    final missed = tester.getCenter(find.text('Missed it'));
    await tester.tapAt(missed);
    await tester.pumpAndSettle();
    expect(find.text('Missed it'), findsOneWidget);
    expect(s.due('de'), hasLength(2));
    await tester.tapAt(missed);
    await tester.tapAt(missed);
    await until(tester, '2 of 2');
    expect(find.text('Show the word'), findsOneWidget);
    expect(s.due('de'), hasLength(1));
  });

  testWidgets('a double tap on the last word still shows the end', (
    tester,
  ) async {
    await open(tester, await store(tester, 12));
    await tap(tester, 'Review 10');
    for (var i = 1; i < 10; i++) {
      await tap(tester, 'Show the word');
      await tap(tester, 'Knew it', then: '${i + 1} of 10');
    }
    await tap(tester, 'Show the word');
    final at = tester.getCenter(find.text('Knew it'));
    await tester.tapAt(at);
    for (var i = 0; i < 100 && find.text('Done').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(find.text('You knew 10 of 10'), findsOneWidget);
    await tap(tester, 'Review 2 more');
    expect(find.text('1 of 2'), findsOneWidget);
  });

  testWidgets('a tap on the photo in My words starts, one on the object '
      'shows the word', (tester) async {
    await open(tester, await store(tester, 1));
    await tester.tapAt(tester.getCenter(find.byType(SmallPhoto)));
    await tester.pumpAndSettle();
    expect(find.text('1 of 1'), findsOneWidget);
    await tester.tap(find.byType(WordSticker), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Knew it'), findsOneWidget);
    expect(voice.said, ['de:W0']);
  });

  testWidgets('no translation, another language, no voice', (tester) async {
    voice.broken = true;
    final s = await store(
      tester,
      2,
      translation: null,
      card: (i) => {
        if (i == 1) 'translation': {'text': 'chose', 'language': 'fr'},
      },
    );
    await open(tester, s);
    await tap(tester, 'Review 2');
    await tap(tester, 'Show the word');
    expect(find.text('Look up'), findsOneWidget);
    await tap(tester, 'Knew it', then: '2 of 2');
    await tap(tester, 'Show the word');
    expect(find.text('chose · French'), findsOneWidget);
    expect(find.text('Look up'), findsOneWidget);
  });

  testWidgets('without the photo it shows the cut-out', (tester) async {
    final s = await store(tester, 1, photos: false);
    await open(tester, s);
    await tap(tester, 'Review 1');
    expect(find.byType(ObjectInPhoto), findsNothing);
    expect(
      find.descendant(
        of: find.byType(ReviewScreen),
        matching: find.byType(CutOut),
      ),
      findsOneWidget,
    );
    expect(find.text('What is this in German?'), findsOneWidget);
    await tap(tester, 'Show the word');
    await tap(tester, 'Missed it', then: 'You knew 0 of 1');
  });

  testWidgets('Wrong word?: change it, delete it, keep it', (tester) async {
    final s = await store(tester, 3);
    await open(tester, s);
    await tap(tester, 'Review 3');
    await tap(tester, 'Show the word');
    await tap(tester, 'Wrong word?');
    expect(find.text('“W0” isn’t right?'), findsOneWidget);
    await tap(tester, 'Keep it');
    expect(find.text('Knew it'), findsOneWidget);

    await tap(tester, 'Wrong word?');
    await tap(tester, 'Change the word');
    expect(find.text('What is it in German?'), findsOneWidget);
    bool canSave() =>
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed !=
        null;
    expect(canSave(), isFalse, reason: 'nothing changed yet');
    await tester.enterText(find.byType(TextField), '  ');
    await tester.pump();
    expect(canSave(), isFalse);
    // Back goes to the answer, not out of the review.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Knew it'), findsOneWidget);

    await tap(tester, 'Wrong word?');
    await tap(tester, 'Change the word');
    await tester.enterText(find.byType(TextField), 'Kissen');
    await tester.pump();
    await tap(tester, 'Save', then: '2 of 3');
    expect(s.has('de', 'W0'), isFalse);
    expect(s.inPhoto(word(s, 'Kissen')), isNotNull);

    await tap(tester, 'Show the word');
    await tap(tester, 'Wrong word?');
    await tap(tester, 'Delete it from My words', then: '3 of 3');
    expect(s.has('de', 'W1'), isFalse);

    // Neither counts.
    await tap(tester, 'Show the word');
    await tap(tester, 'Knew it', then: 'You knew 1 of 1');
  });

  testWidgets('a word changed into the next one is asked once', (tester) async {
    final s = await store(tester, 2);
    await open(tester, s);
    await tap(tester, 'Review 2');
    await tap(tester, 'Show the word');
    await tap(tester, 'Wrong word?');
    await tap(tester, 'Change the word');
    await tester.enterText(find.byType(TextField), 'W1');
    await tester.pump();
    await tap(tester, 'Save', then: '2 of 2');
    await tap(tester, 'Show the word');
    await tap(tester, 'Knew it', then: 'You knew 1 of 1');
    expect(s.cards('de').single.pictures, hasLength(2));
  });

  testWidgets('a rating that could not be stored keeps the word', (
    tester,
  ) async {
    final s = await store(tester, 1);
    await open(tester, s);
    await tap(tester, 'Review 1');
    await tap(tester, 'Show the word');
    final block = Directory('${dir.path}/words.json.tmp')..createSync();
    const failed = 'That couldn’t be stored. Is the phone’s storage full?';
    await tap(tester, 'Knew it', then: failed);
    expect(s.due('de'), hasLength(1));
    block.deleteSync();
    await tap(tester, 'Knew it', then: 'You knew 1 of 1');
  });

  testWidgets('a small phone with large text has room for every step', (
    tester,
  ) async {
    final s = await store(
      tester,
      11,
      card: (i) => {if (i == 0) 'name': 'Toilettenpapierrollenhalter'},
    );
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, s);
    tester.view.physicalSize = const Size(320, 568) * 3;
    Future<void> press(String text, {String? then}) async {
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tap(tester, text, then: then);
    }

    await press('Review 10');
    await press('Show the word');
    await press('Wrong word?');
    await press('Change the word');
    tester.view.viewInsets = const FakeViewPadding(bottom: 250 * 3);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Halter');
    await tester.pump();
    await press('Save', then: '2 of 10');
    tester.view.viewInsets = FakeViewPadding.zero;
    for (var i = 2; i <= 10; i++) {
      await press('Show the word');
      await press('Missed it', then: i < 10 ? '${i + 1} of 10' : 'Done');
    }
    await press('Review 1 more');
    expect(tester.takeException(), isNull);
  });

  test('zooming onto an object never cuts off a wide one', () {
    // A landscape photo fills a phone with less than half of its width.
    final map = CoverMapping(const Size(400, 300), const Size(400, 800));
    const view = Rect.fromLTRB(0, 100, 400, 600);
    const wide = Rect.fromLTRB(0.05, 0.4, 0.95, 0.6);
    final r = MatrixUtils.transformRect(
      zoomOnto(wide, map, view),
      map.rect(wide),
    );
    expect(r.left, greaterThanOrEqualTo(0));
    expect(r.right, lessThanOrEqualTo(400));
    expect(view.top <= r.top && r.bottom <= view.bottom, isTrue);

    // A small one in the corner is brought out from under the bars.
    const corner = Rect.fromLTRB(0, 0, 0.1, 0.1);
    final c = MatrixUtils.transformRect(
      zoomOnto(corner, map, view),
      map.rect(corner),
    );
    expect(c.top, closeTo(view.top, 0.01));
    expect(c.left, closeTo(0, 0.01));
  });
}
