import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nomeo/engine/mirage_result.dart';
import 'package:nomeo/words/word_store.dart';

void main() {
  late Directory dir;
  final jpeg = img.encodeJpg(img.Image(width: 400, height: 300));
  const cup = MirageObject(
    name: 'Tasse',
    box: Rect.fromLTRB(0.2, 0.2, 0.6, 0.7),
    outline: [Offset(0.2, 0.2), Offset(0.6, 0.2), Offset(0.4, 0.7)],
    score: 0.8,
    details: ['weiß', 'links'],
  );

  setUp(() async => dir = await Directory.systemTemp.createTemp('words'));
  tearDown(() => dir.delete(recursive: true));

  Future<void> save(WordStore s, String photo,
          {String language = 'de', MirageObject object = cup}) =>
      s.save(
          language: language,
          photo: photo,
          jpeg: jpeg,
          object: object,
          sceneObjects: const [cup]);

  test('round-trips cards and scenes through words.json', () async {
    final s = await WordStore.open(dir);
    await save(s, 'p1');
    await save(s, 'p1'); // same photo: no second picture
    await save(s, 'p2', object: const MirageObject(
        name: 'tasse', box: Rect.fromLTRB(0, 0, 1, 1), outline: [], score: 1));
    await save(s, 'p1', language: 'fr');

    final again = await WordStore.open(dir);
    final de = again.cards('de');
    expect(de, hasLength(1));
    expect(de.single.name, 'Tasse');
    expect(de.single.box, 1);
    expect([for (final p in de.single.pictures) p.photo], ['p1', 'p2']);
    expect(de.single.pictures.first.details, ['weiß', 'links']);
    expect(again.has('de', 'TASSE'), isTrue);
    expect(again.cards('fr'), hasLength(1));

    final scenes = again.scenes('de');
    expect(scenes, hasLength(2));
    final o = scenes.first.objects.single;
    expect(o.name, 'Tasse');
    expect(o.box, cup.box);
    expect(o.outline, cup.outline);
    expect(await again.file(scenes.first.file).exists(), isTrue);
    expect(File('${dir.path}/words.json.tmp').existsSync(), isFalse);
  });

  test('keeps at most 3 pictures, from different photos', () async {
    final s = await WordStore.open(dir);
    for (final p in ['a', 'b', 'c', 'd']) {
      await save(s, p);
    }
    expect(s.cards('de').single.pictures, hasLength(kMaxPictures));
  });

  test('delete removes the card and its cut-outs, keeps scenes', () async {
    final s = await WordStore.open(dir);
    await save(s, 'p1');
    final card = s.cards('de').single;
    final png = s.file(card.pictures.single.file);
    expect(await png.exists(), isTrue);

    await s.delete(card);
    expect(s.has('de', 'Tasse'), isFalse);
    expect(await png.exists(), isFalse);

    final again = await WordStore.open(dir);
    expect(again.cards('de'), isEmpty);
    expect(again.scenes('de'), hasLength(1));
  });

  test('keeps the translation the card showed, on the card and the picture',
      () async {
    final s = await WordStore.open(dir);
    await s.save(
      language: 'de',
      photo: 'p1',
      jpeg: jpeg,
      object: cup,
      sceneObjects: const [cup],
      translation:
          const SavedTranslation(text: 'cup', language: 'en'),
    );
    final again = await WordStore.open(dir);
    final card = again.cards('de').single;
    expect((card.translation?.text, card.translation?.language), ('cup', 'en'));
    expect(card.pictures.single.translation?.language, 'en');
  });

  test('addTranslation fills in the card and that photo\'s picture', () async {
    const cupEn =
        SavedTranslation(
            text: 'cup', language: 'en');
    final s = await WordStore.open(dir);
    await save(s, 'p1');
    await save(s, 'p2');
    await s.addTranslation(
        language: 'de', name: 'Tasse', photo: 'p1', translation: cupEn);
    final again = await WordStore.open(dir);
    final card = again.cards('de').single;
    expect(card.translation?.text, 'cup');
    expect([for (final p in card.pictures) p.translation?.text], ['cup', null]);

    // A word deleted meanwhile stays deleted.
    await again.delete(card);
    await again.addTranslation(
        language: 'de', name: 'Tasse', photo: 'p1', translation: cupEn);
    expect((await WordStore.open(dir)).cards('de'), isEmpty);
  });

  group('review', () {
    final today = DateTime(2026, 10, 23, 15, 30);

    MirageObject thing(String name) => MirageObject(
        name: name,
        box: const Rect.fromLTRB(0, 0, 1, 1),
        outline: const [],
        score: 1);

    /// A store whose clock starts at [today] and ticks at every look, as
    /// files are named after the time.
    Future<WordStore> open() async {
      var ticks = 0;
      return (await WordStore.open(dir))
        ..now = () => today.add(Duration(microseconds: ticks++));
    }

    WordCard word(WordStore s, String name) =>
        s.cards('de').singleWhere((c) => c.name == name);

    List<String> due(WordStore s) => [for (final c in s.due('de')) c.name];

    /// Makes every write of words.json fail until the directory is gone.
    Directory block() =>
        Directory('${dir.path}/words.json.tmp')..createSync();

    String stored() => File('${dir.path}/words.json').readAsStringSync();

    /// Everything the store holds, as it would be written.
    String held(WordStore s) => jsonEncode([
          for (final l in ['de', 'fr'])
            for (final c in s.cards(l)) c.toJson(),
        ]);

    test('knew moves a word one box up, missed puts it back to box 1',
        () async {
      var day = today;
      final s = (await WordStore.open(dir))..now = () => day;
      await save(s, 'p1');
      final c = word(s, 'Tasse');
      for (final (box, days) in [(2, 3), (3, 7), (4, 14), (5, 30), (6, 60), (6, 60)]) {
        await s.review(c, knew: true);
        expect(c.box, box);
        expect(c.due, DateTime(day.year, day.month, day.day + days));
        expect(s.due('de'), isEmpty);
        // Due from the first minute of that day.
        day = c.due;
        expect(due(s), ['Tasse']);
      }
      for (var box = 1; box <= 6; box++) {
        c.box = box;
        await s.review(c, knew: false);
        expect(c.box, 1);
        expect(c.due, DateTime(day.year, day.month, day.day + 1));
      }

      final again = word(await open(), 'Tasse');
      expect((again.box, again.due), (c.box, c.due));
      expect(again.isNew, isFalse);
    });

    test('asks reviewed words first, then new ones, oldest first', () async {
      final s = await open();
      for (final (i, name) in ['A', 'B', 'C', 'D'].indexed) {
        s.now = () => today.add(Duration(minutes: i));
        await save(s, 'p$i', object: thing(name));
      }
      await save(s, 'p9', language: 'fr', object: thing('E'));
      await s.review(word(s, 'D'), knew: false); // due on the 24th
      s.now = () => today.subtract(const Duration(days: 1));
      await s.review(word(s, 'C'), knew: false); // due on the 23rd
      s.now = () => DateTime(2026, 10, 24);
      expect(due(s), ['C', 'D', 'A', 'B']);
    });

    test('says when the next words come back, by calendar days', () async {
      final s = await open();
      expect(s.nextDue('de'), isNull);
      for (final name in ['A', 'B', 'C']) {
        await save(s, 'p$name', object: thing(name));
      }
      expect(s.nextDue('de'), isNull, reason: 'all are due now');
      await s.review(word(s, 'A'), knew: true);
      await s.review(word(s, 'B'), knew: true);
      // Over the end of summer time in Europe (October 25).
      expect(s.nextDue('de'), (days: 3, words: 2));
      await s.review(word(s, 'C'), knew: false);
      expect(s.nextDue('de'), (days: 1, words: 1));
      expect(s.nextDue('fr'), isNull);
    });

    test('a new word is due even when the clock was set back', () async {
      final s = await open();
      await save(s, 'p1');
      s.now = () => today.subtract(const Duration(hours: 5));
      expect(due(s), ['Tasse']);
    });

    test('saving a reviewed word again leaves its box and day alone', () async {
      final s = await open();
      await save(s, 'p1');
      await s.review(word(s, 'Tasse'), knew: true);
      await save(s, 'p2');
      final c = word(await open(), 'Tasse');
      expect((c.box, c.due), (2, DateTime(2026, 10, 26)));
      expect(c.pictures, hasLength(2));
    });

    test('finds the photo; without it the cut-out; without both no review',
        () async {
      final s = await open();
      await save(s, 'p1');
      await save(s, 'p2');
      final c = word(s, 'Tasse');
      expect(s.inPhoto(c)!.picture.photo, 'p1');
      expect(s.inPhoto(c)!.object.outline, cup.outline);

      s.file(s.inPhoto(c)!.scene.file).deleteSync();
      expect(s.inPhoto(c)!.picture.photo, 'p2');
      s.file(s.inPhoto(c)!.scene.file).writeAsBytesSync(const []);
      expect(s.inPhoto(c), isNull);
      expect(s.cutout(c)!.photo, 'p1');
      expect(due(s), ['Tasse']);

      for (final p in c.pictures) {
        s.file(p.file).deleteSync();
      }
      expect(due(s), isEmpty);
      expect(s.cards('de'), hasLength(1));
    });

    test('a words.json from before reviews loads and is kept as it was',
        () async {
      final old = {
        'version': 1,
        'cards': [
          {
            'language': 'de',
            'name': 'Tasse',
            'added': '2026-09-01T10:00:00.000123',
            'box': 1,
            'due': '2026-09-01T10:00:00.000123',
            'translation': {'text': 'cup', 'language': 'en'},
            'pictures': [
              {
                'file': 'w1.png',
                'photo': 'p1',
                'details': ['weiß', 'links'],
                'translation': {'text': 'cup', 'language': 'en'},
              },
            ],
          },
          {
            'language': 'fr',
            'name': 'chat',
            'added': '2026-09-02T10:00:00.000',
            'box': 1,
            'due': '2026-09-02T10:00:00.000',
            'pictures': [
              {'file': 'w2.png', 'photo': 'p1', 'details': <String>[]},
            ],
          },
        ],
        'scenes': [
          {
            'id': 'p1-de',
            'language': 'de',
            'file': 's1.jpg',
            'added': '2026-09-01T10:00:00.000123',
            'objects': [
              {
                'name': ' tasse',
                'score': 0.8,
                'box': [0.2, 0.2, 0.6, 0.7],
                'outline': [0.2, 0.2, 0.6, 0.2, 0.4, 0.7],
                'details': ['weiß', 'links'],
              },
            ],
          },
        ],
      };
      File('${dir.path}/words.json').writeAsStringSync(jsonEncode(old));
      for (final f in ['w1.png', 'w2.png', 's1.jpg']) {
        File('${dir.path}/$f').writeAsBytesSync(const [1]);
      }
      final before = stored();
      final s = await open();
      expect(stored(), before, reason: 'opening writes nothing');
      expect(due(s), ['Tasse']);
      expect(s.inPhoto(word(s, 'Tasse')), isNotNull);

      // A review changes that word's box and day, nothing else.
      await s.review(word(s, 'Tasse'), knew: true);
      final card = (old['cards']! as List).first as Map;
      card['box'] = 2;
      card['due'] = '2026-10-26T00:00:00.000';
      expect(jsonDecode(stored()), jsonDecode(jsonEncode(old)));
    });

    test('a changed word keeps its pictures, photo and place', () async {
      const cupEn = SavedTranslation(text: 'cup', language: 'en');
      final s = await open();
      await save(s, 'p1');
      await save(s, 'p2');
      await s.addTranslation(
          language: 'de', name: 'Tasse', photo: 'p1', translation: cupEn);
      final old = word(s, 'Tasse');
      await s.review(old, knew: true);
      await s.rename(old, ' Becher ');

      for (final t in [s, await open()]) {
        expect(t.has('de', 'Tasse'), isFalse);
        final c = word(t, 'Becher');
        expect(c.added, old.added);
        expect((c.box, c.due), (1, DateTime(2026, 10, 24)));
        expect(c.translation, isNull);
        expect([for (final p in c.pictures) p.translation], [null, null]);
        expect([for (final p in c.pictures) p.file],
            [for (final p in old.pictures) p.file]);
        expect(t.inPhoto(c)!.object.name, 'Tasse');
        expect(t.cutout(c), isNotNull);
      }

      // Changed once more, and translated later: still found.
      await s.rename(word(s, 'Becher'), 'Krug');
      await s.addTranslation(
          language: 'de', name: 'Krug', photo: 'p1', translation: cupEn);
      expect(s.inPhoto(word(s, 'Krug'))!.object.name, 'Tasse');
      await s.rename(word(s, 'Krug'), '  ');
      expect(s.has('de', 'Krug'), isTrue);
    });

    test('other capitals change the same word', () async {
      final s = await open();
      await save(s, 'p1');
      await s.rename(word(s, 'Tasse'), 'TASSE');
      expect([for (final c in s.cards('de')) c.name], ['TASSE']);
      expect(word(s, 'TASSE').pictures, hasLength(1));
      expect(s.cutout(word(s, 'TASSE')), isNotNull);
      expect(s.inPhoto(word(s, 'TASSE')), isNotNull);
    });

    test('changed into a saved word, they become one', () async {
      const mug = SavedTranslation(text: 'mug', language: 'en');
      final s = await open();
      for (final p in ['a', 'b']) {
        await save(s, p, object: thing('Becher'));
      }
      await s.addTranslation(
          language: 'de', name: 'Becher', photo: 'a', translation: mug);
      await s.review(word(s, 'Becher'), knew: true);
      for (final p in ['b', 'c', 'd']) {
        await save(s, p);
      }
      final cups = [for (final p in word(s, 'Tasse').pictures) s.file(p.file)];
      await s.rename(word(s, 'Tasse'), 'becher');

      final t = await open();
      final c = t.cards('de').single;
      expect(c.name, 'Becher');
      expect((c.box, c.due), (2, DateTime(2026, 10, 26)));
      expect(c.translation?.text, 'mug');
      // One picture per photo (b has one already), three at most.
      expect([for (final p in c.pictures) p.photo], ['a', 'b', 'c']);
      expect([for (final p in c.pictures) p.object], [null, null, 'Tasse']);
      expect([for (final f in cups) f.existsSync()], [false, true, false]);
      for (final p in c.pictures) {
        expect(t.file(p.file).existsSync(), isTrue);
      }
    });

    test('a failed write changes nothing and loses no file', () async {
      final s = await open();
      await save(s, 'p1');
      await save(s, 'p1', object: thing('Becher'));
      await s.review(word(s, 'Tasse'), knew: true);
      final memory = held(s), disk = stored();
      Set<String> files() => {
            for (final f in dir.listSync().whereType<File>())
              f.uri.pathSegments.last,
          };
      final before = files();

      final blocked = block();
      for (final change in [
        () => s.review(word(s, 'Tasse'), knew: true),
        () => s.review(word(s, 'Tasse'), knew: false),
        () => s.rename(word(s, 'Tasse'), 'Krug'),
        () => s.rename(word(s, 'Tasse'), 'TASSE'),
        () => s.rename(word(s, 'Tasse'), 'Becher'),
        () => s.delete(word(s, 'Tasse')),
      ]) {
        await expectLater(change(), throwsA(isA<FileSystemException>()));
        expect(held(s), memory);
        expect(stored(), disk);
        expect(files(), before);
      }

      // And the store goes on once there is room again.
      blocked.deleteSync();
      await s.review(word(s, 'Tasse'), knew: true);
      expect(word(await open(), 'Tasse').box, 3);
    });

    test('a word deleted meanwhile stays deleted', () async {
      final s = await open();
      await save(s, 'p1');
      final c = word(s, 'Tasse');
      await s.delete(c);
      await s.review(c, knew: true);
      await s.rename(c, 'Becher');
      expect(s.cards('de'), isEmpty);
      expect((await open()).cards('de'), isEmpty);
    });
  });
}
