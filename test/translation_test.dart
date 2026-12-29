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
    'Boden\tground|soil|floor\nDecke\ttablecloth|blanket|ceiling\n',
  );
  final fr = Glossary.parse('fr', 'plafond\tceiling\ntapis\tcarpet\n');
  final en = Glossary.parse('en', 'floor\tfloor\n');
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

  group('translationOf', () {
    String? pick(String word, Glossary main, List<Named> second) =>
        translationOf(
          learn: de,
          main: main,
          word: word,
          box: here,
          second: second,
        );

    test('the scan\'s name at the same spot, when it means the same', () {
      expect(pick('Boden', en, [(name: 'floor', box: here)]), 'floor');
      expect(pick('Boden', en, [(name: 'ground', box: here)]), 'ground');
      expect(pick('Decke', fr, [(name: 'plafond', box: here)]), 'plafond');
    });

    test('nothing when it means something else, or is not known', () {
      expect(pick('Boden', fr, [(name: 'tapis', box: here)]), isNull);
      expect(pick('Boden', en, [(name: 'girl', box: here)]), isNull);
      expect(pick('Decke', fr, [(name: 'plafond en bois', box: here)]), isNull);
      expect(pick('Xylofrumpf', en, [(name: 'floor', box: here)]), isNull);
    });

    test('nothing without a box at the same spot', () {
      // IoU 0.4 with [here]: under matchIou (0.5).
      final aside = box(0.1, 0.1, 0.26, 0.5);
      expect(pick('Boden', en, [(name: 'floor', box: aside)]), isNull);
      expect(pick('Boden', en, const []), isNull);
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
        glossary: (code) async => switch (code) {
          'de' => de,
          'fr' => fr,
          _ => en,
        },
      );
    });

    test('the card waits for the second scan, then uses it', () async {
      final first = scans.run(jpeg, 'de', 'en');
      expect(scans.second, isNull);
      firsts['de']!.complete('stickers');
      expect(await first, 'stickers');
      final second = scans.second!;
      expect(second.ready, isFalse);
      expect(second.translate('Boden', here), isNull);
      seconds['en']!.complete([(name: 'floor', box: here)]);
      await second.done;
      expect(second.translate('Boden', here), 'floor');
    });

    test('a failed second scan gives no translation', () async {
      final first = scans.run(jpeg, 'de', 'en');
      firsts['de']!.complete('stickers');
      await first;
      seconds['en']!.completeError(StateError('engine'));
      await scans.second!.done;
      expect(scans.second!.ready, isTrue);
      expect(scans.second!.translate('Boden', here), isNull);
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
      expect(scans.second!.translate('Boden', here), 'floor');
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
