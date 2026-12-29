import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nomeo/glossary.dart';

void main() {
  Glossary glossary(String code, List<String> lines) =>
      Glossary.parse(code, lines.join('\n'));

  group('sameMeaning', () {
    final fr = glossary('fr', [
      'basket\tbasketball|sneaker|#1',
      'sol\tground|#2',
      '=baskets\tbasket',
      'réverbère\tstreetlight',
    ]);
    final de = glossary('de', [
      'Turnschuh\tsneaker|#1',
      'Boden\tsoil|#2',
      'Tisch\ttable',
      'Straßenlaterne\tstreetlight',
      '=Turnschuhe\tTurnschuh',
    ]);

    test('through a shared English word or translation table', () {
      expect(sameMeaning(fr, 'basket', de, 'Turnschuh'), isTrue);
      expect(sameMeaning(fr, 'sol', de, 'Boden'), isTrue);
      expect(sameMeaning(fr, 'sol', de, 'Tisch'), isFalse);
    });

    test('a singular is no plural', () {
      expect(sameMeaning(fr, 'baskets', de, 'Turnschuhe'), isTrue);
      expect(sameMeaning(fr, 'baskets', de, 'Turnschuh'), isFalse);
      expect(sameMeaning(fr, 'basket', de, 'Turnschuhe'), isFalse);
    });

    test('a plural that is also a word of its own', () {
      final fr = glossary('fr', [
        'jumelle\tfemaletwin',
        'jumelles\t#3',
        '=jumelles\tjumelle',
      ]);
      final de = glossary('de', [
        'Fernglas\t#3',
        'Zwillingsschwester\tfemaletwin',
        '=Ferngläser\tFernglas',
        '=Zwillingsschwestern\tZwillingsschwester',
      ]);
      expect(sameMeaning(fr, 'jumelles', de, 'Fernglas'), isTrue);
      expect(sameMeaning(fr, 'jumelles', de, 'Zwillingsschwestern'), isTrue);
      expect(sameMeaning(fr, 'jumelles', de, 'Ferngläser'), isFalse);
      expect(sameMeaning(fr, 'jumelle', de, 'Fernglas'), isFalse);
    });

    test('never only part of a name', () {
      expect(sameMeaning(fr, 'sol en bois', de, 'Boden'), isFalse);
      expect(sameMeaning(fr, 'sol', de, 'Holzboden'), isFalse);
    });

    test('English words mean themselves, however they are spaced', () {
      final en = glossary('en', ['sneaker\tsneaker|#1', '=sneakers\tsneaker']);
      expect(sameMeaning(fr, 'réverbère', en, 'street light'), isTrue);
      expect(sameMeaning(en, 'a street-light', de, 'Straßenlaterne'), isTrue);
      expect(sameMeaning(fr, 'baskets', en, 'sneakers'), isTrue);
      expect(sameMeaning(fr, 'baskets', en, 'sneaker'), isFalse);
    });

    test('forgives the case Mirage wrote it in; unknown words match nothing',
        () {
      expect(sameMeaning(fr, ' Sol ', de, 'boden'), isTrue);
      expect(sameMeaning(fr, 'xyz', de, 'xyz'), isFalse);
      expect(sameMeaning(fr, '', de, ''), isFalse);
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

  test('the shipped glossaries tell right from wrong', () {
    final all = {
      for (final c in ['de', 'en', 'es', 'fr', 'it', 'nl', 'pl'])
        c: Glossary.decode(
          c,
          File('assets/glossary/$c.tsv.gz').readAsBytesSync(),
        ),
    };
    bool same(String a, String word, String b, String name) =>
        sameMeaning(all[a]!, word, all[b]!, name);
    // The same thing in every language.
    const dog = {
      'de': 'Hund', 'en': 'dog', 'es': 'perro', 'fr': 'chien', //
      'it': 'cane', 'nl': 'hond', 'pl': 'pies',
    };
    for (final MapEntry(key: a, value: word) in dog.entries) {
      for (final MapEntry(key: b, value: name) in dog.entries) {
        expect(same(a, word, b, name), isTrue, reason: '$word, $name');
      }
    }
    // Every meaning counts; the scan says which.
    expect(same('de', 'Boden', 'en', 'floor'), isTrue);
    expect(same('de', 'Boden', 'en', 'ground'), isTrue);
    expect(same('de', 'Decke', 'fr', 'plafond'), isTrue);
    expect(same('de', 'Decke', 'fr', 'couverture'), isTrue);
    expect(same('fr', 'jumelles', 'en', 'binoculars'), isTrue);
    expect(same('fr', 'baskets', 'de', 'Turnschuhe'), isTrue);
    expect(same('fr', 'baskets', 'de', 'Turnschuh'), isFalse);
    expect(same('fr', 'porte', 'de', 'Schranktür'), isFalse);
    expect(same('de', 'Boden', 'fr', 'tapis'), isFalse);
  });
}
