import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nomeo/glossary.dart';

void main() {
  group('lookup', () {
    final de = Glossary.parse('de', [
      '#\ten\tpt\tfr\tes\tit\tnl\tpl',
      'Boden\tfloor\tchão\tsol\tsuelo\tpavimento\tvloer\tpodłoga',
      'Rolle\troll\trolo\trouleau\trollo\trotolo\trol\trolka',
      'Waschbecken\tsink\tlavatório\tlavabo\tlavabo\tlavandino\twastafel\tumywalka',
      // A word Wiktionary knows only in English.
      'Toilettendeckel\ttoilet lid',
      '=Böden\tBoden',
    ].join('\n'));

    test('finds the exact word in the main language', () {
      expect(de.translate('Boden', 'pt'), const Translation('chão'));
      expect(de.translate('Boden', 'pl'), const Translation('podłoga'));
      expect(de.translate('Boden', 'en'), const Translation('floor'));
    });

    test('maps a plural to its word', () {
      expect(de.translate('Böden', 'pt'), const Translation('chão'));
    });

    test('forgives the case Mirage wrote it in', () {
      expect(de.translate('boden', 'fr'), const Translation('sol'));
      expect(de.translate(' Boden ', 'fr'), const Translation('sol'));
    });

    test('falls back to a compound\'s last part, marked partial', () {
      expect(
        de.translate('Toilettenpapierrolle', 'pt'),
        const Translation('rolo', partial: true),
      );
      // The longest known ending wins (Waschbecken, not Becken).
      expect(
        de.translate('Keramikwaschbecken', 'en'),
        const Translation('sink', partial: true),
      );
    });

    test('falls back to a phrase\'s head noun, on the side the language puts it',
        () {
      final fr = Glossary.parse('fr', '#\ten\tpt\nporte\tdoor\tporta\n');
      expect(fr.translate('porte en bois', 'pt'),
          const Translation('porta', partial: true));
      final en = Glossary.parse('en', '#\tpt\tde\ndoor\tporta\tTür\n');
      expect(en.translate('wooden door', 'pt'),
          const Translation('porta', partial: true));
      // Polish adjectives come before or after.
      final pl = Glossary.parse('pl', '#\ten\tpt\ndrzwi\tdoor\tporta\n'
          'lampa\tlamp\tcandeeiro\n');
      expect(pl.translate('drewniane drzwi', 'pt'),
          const Translation('porta', partial: true));
      expect(pl.translate('lampa sufitowa', 'pt'),
          const Translation('candeeiro', partial: true));
    });

    test('shows the English meaning, marked, when the main language has none',
        () {
      expect(
        de.translate('Toilettendeckel', 'pt'),
        const Translation('toilet lid', english: true),
      );
    });

    test('never guesses: unknown words and short endings give nothing', () {
      expect(de.translate('Xylofrumpf', 'pt'), isNull);
      expect(de.translate('', 'pt'), isNull);
      // Only languages that compound head-last split words.
      final fr = Glossary.parse('fr', '#\ten\tpt\nrouleau\troll\trolo\n');
      expect(fr.translate('superrouleau', 'pt'), isNull);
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
      expect(de.translate('Boden', 'pt')?.text, 'chão');
      expect(de.translate('Lastwagen', 'pt')?.text, 'camião');
      expect(de.translate('Toilettenpapierrolle', 'pt')?.text,
          'rolo de papel higiénico');
    });

    for (final code in ['de', 'fr', 'es', 'it', 'nl', 'pl', 'en']) {
      test('$code finds most of Mirage\'s names in every main language', () {
        final g = asset(code);
        final words = names[code]!.keys.cast<String>().toList();
        for (final into in ['pt', 'en', 'de', 'fr', 'es', 'it', 'nl', 'pl']) {
          if (into == code) continue;
          final found = words.where((w) => g.translate(w, into) != null);
          expect(found.length / words.length, greaterThan(0.6),
              reason: '$code → $into');
        }
      });
    }
  });
}
