import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nomeo/glossary.dart';
import 'package:nomeo/translation.dart';

Box box(double l, double t, double r, double b) =>
    (left: l, top: t, right: r, bottom: b);

void main() {
  final de = Glossary.parse(
    'de',
    [
      '#\ten\tfr\tes\tit\tnl\tpl',
      'Boden\tground\tsol\tsuelo\tsuolo\tgrond\tziemia',
      'Decke\tblanket\tcouverture\tmanta\tcoperta\tdeken\tkoc',
      'Rolle\troll\trouleau\trollo\trotolo\trol\trolka',
      '~Boden\tsoil|sea bottom|floor|attic',
      '~Decke\ttablecloth|ceiling',
    ].join('\n'),
  );
  final fr = Glossary.parse(
    'fr',
    [
      '#\ten\tde\tes\tit\tnl\tpl',
      'plafond\tceiling\tDecke\ttecho\tsoffitto\tplafond\tsufit',
      'tapis\tcarpet\tTeppich\talfombra\ttappeto\ttapijt\tdywan',
    ].join('\n'),
  );
  final here = box(0.1, 0.1, 0.5, 0.5);

  group('box matching', () {
    test('iou is 1 for the same box, 0 apart, in between when overlapping', () {
      expect(iou(here, here), 1);
      expect(iou(here, box(0.6, 0.6, 0.9, 0.9)), 0);
      expect(iou(box(0, 0, 2, 1), box(1, 0, 3, 1)), closeTo(1 / 3, 1e-9));
    });

    test('bestMatch picks the most overlapping box', () {
      final (m, s) = bestMatch(here, [
        (name: 'far', box: box(0.6, 0.6, 0.9, 0.9)),
        (name: 'near', box: box(0.1, 0.1, 0.5, 0.45)),
        (name: 'half', box: box(0.3, 0.1, 0.7, 0.5)),
      ]);
      expect(m?.name, 'near');
      expect(s, closeTo(0.875, 1e-9));
      expect(bestMatch(here, const []), (null, 0.0));
    });
  });

  group('agreement and fallback', () {
    Choice pick(String word, String into, List<Named> second) =>
        chooseTranslation(
          learn: de,
          main: into == 'en' ? null : fr,
          into: into,
          word: word,
          box: here,
          second: second,
        );

    test('a matching scan name that is one of the senses is shown', () {
      final c = pick('Boden', 'en', [(name: 'floor', box: here)]);
      expect(c.translation, const Translation('floor'));
      expect((c.level, c.agreed, c.scanName), (Level.scan, true, 'floor'));
    });

    test('another main language agrees through its English', () {
      final c = pick('Decke', 'fr', [(name: 'plafond', box: here)]);
      expect(c.translation, const Translation('plafond'));
      expect(c.level, Level.scan);
    });

    test('a name that is no sense falls back to the glossary', () {
      final c = pick('Boden', 'fr', [(name: 'tapis', box: here)]);
      expect(c.translation, const Translation('sol'));
      expect((c.level, c.agreed, c.scanName), (Level.exact, false, 'tapis'));
    });

    test('a name the glossary doesn\'t know whole is no agreement', () {
      // plafond en bois is a ceiling, but not what Decke means.
      final c = pick('Decke', 'fr', [(name: 'plafond en bois', box: here)]);
      expect(c.translation, const Translation('couverture'));
      expect((c.level, c.agreed), (Level.exact, false));
    });

    test('singular and plural only agree with their own', () {
      final learn = Glossary.parse(
        'fr',
        '#\ten\tde\nbasket\tsneaker\tTurnschuh\n=baskets\tbasket\n',
      );
      final german = Glossary.parse(
        'de',
        '#\ten\nTurnschuh\tsneaker\n=Turnschuhe\tTurnschuh\n',
      );
      final english = Glossary.parse('en', '#\tde\nsneaker\tx\n=sneakers\tsneaker\n');
      String? card(String word, String name, Glossary main) =>
          chooseTranslation(
            learn: learn,
            main: main,
            into: main.language,
            word: word,
            box: here,
            second: [(name: name, box: here)],
          ).translation?.text;
      for (final name in ['Turnschuh', 'Turnschuhe']) {
        expect(card('basket', name, german), 'Turnschuh');
        expect(card('baskets', name, german), 'Turnschuhe');
      }
      for (final name in ['sneaker', 'sneakers']) {
        expect(card('basket', name, english), 'sneaker');
        expect(card('baskets', name, english), 'sneakers');
      }
    });

    test('the English stand-in is not a name in the main language', () {
      final learn = Glossary.parse('de', '#\ten\tfr\nDeckel\tlid\n');
      final c = chooseTranslation(
        learn: learn,
        main: fr,
        into: 'fr',
        word: 'Deckel',
        box: here,
        second: [(name: 'lid', box: here)],
      );
      expect(c.translation, const Translation('lid', english: true));
      expect(c.level, Level.en);
    });

    test('a box below the IoU threshold is no match', () {
      // IoU 0.4 with [here]: under matchIou (0.5).
      final c = pick('Boden', 'en', [
        (name: 'floor', box: box(0.1, 0.1, 0.26, 0.5)),
      ]);
      expect(c.translation, const Translation('ground'));
      expect(c.scanName, isNull);
    });

    test('without a second scan, the chain decides: exact or nothing', () {
      expect(
        pick('Boden', 'it', const []).translation,
        const Translation('suolo'),
      );
      expect(pick('Xylofrumpf', 'fr', const []).level, Level.lookup);
    });
  });

  group('PhotoScans', () {
    final jpeg = Uint8List(1);
    late Map<String, Completer<String>> firsts;
    late Map<String, Completer<List<Named>>> seconds;
    late PhotoScans<String> scans;
    setUp(() {
      firsts = {};
      seconds = {};
      scans = PhotoScans<String>(
        firstScan: (_, learn) => (firsts[learn] = Completer()).future,
        secondScan: (_, into) => (seconds[into] = Completer()).future,
        glossary: (code) async => code == 'de' ? de : fr,
      );
    });

    test('the card waits for the second scan, then uses it', () async {
      final first = scans.run(jpeg, 'de', 'en');
      expect(scans.second, isNull);
      firsts['de']!.complete('stickers');
      expect(await first, 'stickers');
      final second = scans.second!;
      expect(second.ready, isFalse);
      expect(second.choose('Boden', here), isNull);
      seconds['en']!.complete([(name: 'floor', box: here)]);
      await second.done;
      expect(
        second.choose('Boden', here)?.translation,
        const Translation('floor'),
      );
    });

    test('a failed second scan leaves the glossary to answer', () async {
      final first = scans.run(jpeg, 'de', 'en');
      firsts['de']!.complete('stickers');
      await first;
      seconds['en']!.completeError(StateError('engine'));
      await scans.second!.done;
      expect(
        scans.second!.choose('Boden', here)?.translation,
        const Translation('ground'),
      );
    });

    test('a language change mid-scan drops the older run', () async {
      final old = scans.run(jpeg, 'de', 'en');
      final fresh = scans.run(jpeg, 'fr', 'de');
      firsts['de']!.complete('German stickers');
      expect(await old, isNull);
      expect(scans.second, isNull);
      firsts['fr']!.complete('French stickers');
      expect(await fresh, 'French stickers');
      expect(scans.second!.into, 'de');
      expect(seconds.keys, ['de']);
    });

    test('a failed re-scan keeps the second scan of the stickers shown',
        () async {
      final first = scans.run(jpeg, 'de', 'en');
      firsts['de']!.complete('stickers');
      await first;
      seconds['en']!.complete([(name: 'floor', box: here)]);
      final shown = scans.second!;
      await shown.done;

      final rescan = scans.run(jpeg, 'fr', 'en');
      expect(scans.second, shown);
      final failed = expectLater(rescan, throwsStateError);
      firsts['fr']!.completeError(StateError('engine'));
      await failed;
      expect(scans.second, shown);
      expect(
        scans.second!.choose('Boden', here)?.translation,
        const Translation('floor'),
      );
    });

    test('a failure of a dropped run is not reported', () async {
      final old = scans.run(jpeg, 'de', 'en');
      final fresh = scans.run(jpeg, 'fr', 'de');
      firsts['de']!.completeError(StateError('engine'));
      expect(await old, isNull);
      firsts['fr']!.complete('French stickers');
      expect(await fresh, 'French stickers');
    });

    test('clear drops a run whose first scan is still out', () async {
      final run = scans.run(jpeg, 'de', 'en');
      scans.clear();
      firsts['de']!.complete('stickers');
      expect(await run, isNull);
      expect(scans.second, isNull);
    });
  });
}
