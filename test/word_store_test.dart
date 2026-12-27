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
          const SavedTranslation(text: 'cup', language: 'en', level: 'scan'),
    );
    final again = await WordStore.open(dir);
    final card = again.cards('de').single;
    expect((card.translation?.text, card.translation?.level), ('cup', 'scan'));
    expect(card.pictures.single.translation?.language, 'en');
  });

  test('addTranslation fills in the card and that photo\'s picture', () async {
    const cupEn =
        SavedTranslation(
            text: 'cup', language: 'en', level: 'scan', partial: true);
    final s = await WordStore.open(dir);
    await save(s, 'p1');
    await save(s, 'p2');
    await s.addTranslation(
        language: 'de', name: 'Tasse', photo: 'p1', translation: cupEn);
    final again = await WordStore.open(dir);
    final card = again.cards('de').single;
    expect(card.translation?.text, 'cup');
    expect(card.translation?.partial, isTrue);
    expect([for (final p in card.pictures) p.translation?.text], ['cup', null]);

    // A word deleted meanwhile stays deleted.
    await again.delete(card);
    await again.addTranslation(
        language: 'de', name: 'Tasse', photo: 'p1', translation: cupEn);
    expect((await WordStore.open(dir)).cards('de'), isEmpty);
  });
}
