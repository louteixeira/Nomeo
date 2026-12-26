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

    test('maps a plural to its word', () {
      expect(de.translate('Böden', 'it'), const Translation('pavimento'));
    });

    test('forgives the case Mirage wrote it in', () {
      expect(de.translate('boden', 'fr'), const Translation('sol'));
      expect(de.translate(' Boden ', 'fr'), const Translation('sol'));
    });

    test('falls back to a compound\'s last part, marked partial', () {
      expect(
        de.translate('Toilettenpapierrolle', 'fr'),
        const Translation('rouleau', partial: true),
      );
      // The longest known ending wins (Waschbecken, not Becken).
      expect(
        de.translate('Keramikwaschbecken', 'en'),
        const Translation('sink', partial: true),
      );
    });

    test(
      'falls back to a phrase\'s head noun, on the side the language puts it',
      () {
        final fr = Glossary.parse('fr', '#\ten\tit\nporte\tdoor\tporta\n');
        expect(
          fr.translate('porte en bois', 'it'),
          const Translation('porta', partial: true),
        );
        final en = Glossary.parse('en', '#\tit\tde\ndoor\tporta\tTür\n');
        expect(
          en.translate('wooden door', 'de'),
          const Translation('Tür', partial: true),
        );
        // Polish adjectives come before or after.
        final pl = Glossary.parse(
          'pl',
          '#\ten\tde\ndrzwi\tdoor\tTür\n'
              'lampa\tlamp\tLampe\n',
        );
        expect(
          pl.translate('drewniane drzwi', 'de'),
          const Translation('Tür', partial: true),
        );
        expect(
          pl.translate('lampa sufitowa', 'de'),
          const Translation('Lampe', partial: true),
        );
      },
    );

    test(
      'shows the English meaning, marked, when the main language has none',
      () {
        expect(
          de.translate('Toilettendeckel', 'fr'),
          const Translation('toilet lid', english: true),
        );
      },
    );

    test('never guesses: unknown words and short endings give nothing', () {
      expect(de.translate('Xylofrumpf', 'fr'), isNull);
      expect(de.translate('', 'fr'), isNull);
      // Only languages that compound head-last split words.
      final fr = Glossary.parse('fr', '#\ten\tde\nrouleau\troll\tRolle\n');
      expect(fr.translate('superrouleau', 'de'), isNull);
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

    for (final code in ['de', 'fr', 'es', 'it', 'nl', 'pl', 'en']) {
      test('$code finds most of Mirage\'s names in every main language', () {
        final g = asset(code);
        final words = names[code]!.keys.cast<String>().toList();
        for (final into in ['en', 'de', 'fr', 'es', 'it', 'nl', 'pl']) {
          if (into == code) continue;
          final found = words.where((w) => g.translate(w, into) != null);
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
