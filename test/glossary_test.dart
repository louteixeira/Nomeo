import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nomeo/glossary.dart';

void main() {
  group('lookup', () {
    final de = Glossary.parse(
      'de',
      [
        '#\ten\tfr\tes\tit\tnl\tpl',
        'Boden\tfloor\tsol\tsuelo\tpavimento\tvloer\tpodłoga',
        'Rolle\troll\trouleau\trollo\trotolo\trol\trolka',
        'Waschbecken\tsink\tlavabo\tlavabo\tlavandino\twastafel\tumywalka',
        // A word Wiktionary knows only in English.
        'Toilettendeckel\ttoilet lid',
        '=Böden\tBoden',
      ].join('\n'),
    );

    test('finds the exact word in the main language', () {
      expect(de.translate('Boden', 'it'), const Translation('pavimento'));
      expect(de.translate('Boden', 'pl'), const Translation('podłoga'));
      expect(de.translate('Boden', 'en'), const Translation('floor'));
    });

    test('translates a plural as a plural, or not at all', () {
      final it = Glossary.parse(
        'it',
        '#\ten\npavimento\tfloor\n=pavimenti\tpavimento\n',
      );
      expect(de.translate('Böden', 'it', it), const Translation('pavimenti'));
      expect(de.lookup('Böden', 'it', it).$2, Level.base);
      // The plural isn't known: not the singular.
      expect(de.translate('Böden', 'fr'), isNull);
      expect(
        de.translate('Böden', 'fr', Glossary.parse('fr', '#\ten\nsol\tfloor\n')),
        isNull,
      );
    });

    test('forgives the case Mirage wrote it in', () {
      expect(de.translate('boden', 'fr'), const Translation('sol'));
      expect(de.translate(' Boden ', 'fr'), const Translation('sol'));
    });

    test('never gives only part of a name', () {
      expect(de.translate('Toilettenpapierrolle', 'fr'), isNull);
      final fr = Glossary.parse('fr', '#\ten\tde\ntapis\tcarpet\tTeppich\n');
      expect(fr.translate('tapis vert', 'de'), isNull);
      final pl = Glossary.parse('pl', '#\ten\tde\ndrzwi\tdoor\tTür\n');
      expect(pl.translate('drewniane drzwi', 'de'), isNull);
    });

    test(
      'shows the English meaning, marked, when the main language has none',
      () {
        expect(
          de.translate('Toilettendeckel', 'fr'),
          const Translation('toilet lid', english: true),
        );
      },
    );

    test('never guesses: unknown words give nothing', () {
      expect(de.translate('Xylofrumpf', 'fr'), isNull);
      expect(de.translate('', 'fr'), isNull);
    });
  });

  group('plural', () {
    String? plural(String code, String word, List<String> listed) =>
        Glossary.parse(
          code,
          ['#\ten', '$word\tx', for (final f in listed) '=$f\t$word'].join('\n'),
        ).plural(word);

    test('takes the only one listed, the regular one or the nominative', () {
      expect(plural('fr', 'cheval', ['chevaux']), 'chevaux');
      expect(plural('fr', 'document', ['documens', 'documents']), 'documents');
      expect(plural('de', 'Turnschuh', ['Turnschuhe', 'Turnschuhen']),
          'Turnschuhe');
      expect(plural('pl', 'obraz', ['obrazach', 'obrazami', 'obrazy']), 'obrazy');
    });

    test('keeps nouns that don\'t change', () {
      expect(plural('de', 'Rahmen', []), 'Rahmen');
      expect(plural('fr', 'tapis', []), 'tapis');
      expect(plural('en', 'scissors', []), 'scissors');
      expect(plural('it', 'caffè', []), 'caffè');
    });

    test('is unknown rather than guessed', () {
      expect(plural('de', 'Bank', ['Banken', 'Bänke']), isNull);
      expect(plural('de', 'Hügel', ['Hügeln']), isNull);
      expect(plural('de', 'Rolle', []), isNull);
    });
  });

  test('wiktionaryUrl opens the word at its language section', () {
    expect(
      wiktionaryUrl('lampa sufitowa', 'Polish').toString(),
      'https://en.wiktionary.org/wiki/lampa_sufitowa#Polish',
    );
    expect(
      wiktionaryUrl('Böden', 'German').toString(),
      'https://en.wiktionary.org/wiki/B%C3%B6den#German',
    );
  });

  // The shipped assets against every name Mirage gave for 23 COCO photos
  // (tool/glossary/data/mirage_names.json).
  group('shipped glossaries', () {
    final names = (jsonDecode(
      File('tool/glossary/data/mirage_names.json').readAsStringSync(),
    ) as Map).cast<String, Map>();
    Glossary asset(String code) => Glossary.decode(
      code,
      File('assets/glossary/$code.tsv.gz').readAsBytesSync(),
    );

    test('checked senses: a floor is a floor', () {
      final de = asset('de');
      expect(de.translate('Boden', 'en')?.text, 'floor');
      expect(de.translate('Boden', 'fr')?.text, 'sol');
      expect(de.translate('Lastwagen', 'fr')?.text, 'camion');
      expect(
        de.translate('Toilettenpapierrolle', 'fr')?.text,
        'rouleau de papier toilette',
      );
      // Rows the translation benchmark corrected.
      final fr = asset('fr'), pl = asset('pl');
      expect(fr.translate('lampadaire', 'en')?.text, 'street lamp');
      expect(pl.translate('ręka', 'en')?.text, 'hand');
      expect(pl.translate('rama na zdjęcie', 'de')?.text, 'Bilderrahmen');
      expect(pl.translate('rakieta tenisowa', 'en')?.text, 'tennis racket');
      expect(pl.translate('mat', 'de')?.text, 'Matte');
      expect(fr.translate('voie ferrée', 'de')?.text, 'Gleis');
    });

    late final all = {
      for (final c in ['de', 'fr', 'es', 'it', 'nl', 'pl', 'en']) c: asset(c),
    };
    for (final code in ['de', 'fr', 'es', 'it', 'nl', 'pl', 'en']) {
      test('$code finds most of Mirage\'s names in every main language', () {
        final g = all[code]!;
        final words = names[code]!.keys.cast<String>().toList();
        for (final into in ['en', 'de', 'fr', 'es', 'it', 'nl', 'pl']) {
          if (into == code) continue;
          final found = words.where((w) => g.translate(w, into, all[into]) != null);
          expect(
            found.length / words.length,
            greaterThan(0.6),
            reason: '$code → $into',
          );
        }
      });
    }
  });
}
