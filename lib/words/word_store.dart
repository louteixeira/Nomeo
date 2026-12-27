import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:path_provider/path_provider.dart';

import '../engine/cutout.dart';
import '../engine/mirage_result.dart';

/// Pictures kept per word: a few photos carry the meaning better than one.
const int kMaxPictures = 3;

/// One cut-out of a word, from one photo.
class WordPicture {
  const WordPicture({
    required this.file,
    required this.photo,
    this.details = const [],
    this.translation,
  });

  /// PNG file name inside the store's directory.
  final String file;

  /// Which photo it was cut from; a word keeps one picture per photo.
  final String photo;

  /// Mirage's detail words for the object in that photo.
  final List<String> details;

  /// What the word card showed for it in that photo, when anything.
  final SavedTranslation? translation;

  Map<String, Object?> toJson() => {
        'file': file,
        'photo': photo,
        'details': details,
        if (translation case final t?) 'translation': t.toJson(),
      };

  factory WordPicture.fromJson(Map<String, Object?> j) => WordPicture(
        file: j['file'] as String,
        photo: j['photo'] as String,
        details: [for (final d in j['details'] as List? ?? const []) '$d'],
        translation: switch (j['translation']) {
          final Map t => SavedTranslation.fromJson(t.cast()),
          _ => null,
        },
      );
}

/// The translation a word card showed when the word was saved: its text, the
/// language it is in, and how it was chosen (`scan`, `exact`, `base`, `head`
/// or `en`, as lib/glossary.dart's Level).
class SavedTranslation {
  const SavedTranslation({
    required this.text,
    required this.language,
    required this.level,
    this.partial = false,
  });

  final String text;
  final String language;
  final String level;

  /// The card showed it as "≈ …": only the word's head is translated.
  final bool partial;

  Map<String, Object?> toJson() => {
        'text': text,
        'language': language,
        'level': level,
        if (partial) 'partial': true,
      };

  factory SavedTranslation.fromJson(Map<String, Object?> j) => SavedTranslation(
        text: j['text'] as String,
        language: j['language'] as String,
        level: j['level'] as String,
        partial: j['partial'] == true,
      );
}

/// A saved word: one per language and lowercase name.
class WordCard {
  WordCard({
    required this.language,
    required this.name,
    required this.added,
    required this.due,
    this.box = 1,
    this.translation,
    List<WordPicture>? pictures,
  }) : pictures = pictures ?? [];

  /// Language code, from the picker (`de`, `fr`…).
  final String language;

  /// The word as Mirage first wrote it.
  final String name;
  final DateTime added;

  /// Review state for spaced repetition: the box, and when it is next due.
  int box;
  DateTime due;

  final List<WordPicture> pictures;

  /// The translation shown the last time the word was saved.
  SavedTranslation? translation;

  String get key => wordKey(language, name);

  Map<String, Object?> toJson() => {
        'language': language,
        'name': name,
        'added': added.toIso8601String(),
        'box': box,
        'due': due.toIso8601String(),
        if (translation case final t?) 'translation': t.toJson(),
        'pictures': [for (final p in pictures) p.toJson()],
      };

  factory WordCard.fromJson(Map<String, Object?> j) => WordCard(
        language: j['language'] as String,
        name: j['name'] as String,
        added: DateTime.parse(j['added'] as String),
        due: DateTime.parse(j['due'] as String),
        box: j['box'] as int? ?? 1,
        translation: switch (j['translation']) {
          final Map t => SavedTranslation.fromJson(t.cast()),
          _ => null,
        },
        pictures: [
          for (final p in j['pictures'] as List? ?? const [])
            WordPicture.fromJson((p as Map).cast()),
        ],
      );
}

/// A photo kept for quizzes: the shrunk JPEG and the labelled objects on it,
/// named in [language].
class Scene {
  const Scene({
    required this.id,
    required this.language,
    required this.file,
    required this.objects,
    required this.added,
  });

  final String id;
  final String language;

  /// JPEG file name inside the store's directory.
  final String file;
  final List<MirageObject> objects;
  final DateTime added;

  Map<String, Object?> toJson() => {
        'id': id,
        'language': language,
        'file': file,
        'added': added.toIso8601String(),
        'objects': [
          for (final o in objects)
            {
              'name': o.name,
              'score': o.score,
              'box': [o.box.left, o.box.top, o.box.right, o.box.bottom],
              'outline': [for (final p in o.outline) ...[p.dx, p.dy]],
              'details': o.details,
            },
        ],
      };

  factory Scene.fromJson(Map<String, Object?> j) => Scene(
        id: j['id'] as String,
        language: j['language'] as String,
        file: j['file'] as String,
        added: DateTime.parse(j['added'] as String),
        objects: [
          for (final o in (j['objects'] as List).cast<Map>())
            MirageObject(
              name: o['name'] as String,
              score: (o['score'] as num).toDouble(),
              box: switch (o['box'] as List) {
                [final num l, final num t, final num r, final num b] =>
                  Rect.fromLTRB(l.toDouble(), t.toDouble(), r.toDouble(),
                      b.toDouble()),
                _ => throw const FormatException('Bad box'),
              },
              outline: [
                for (final xy in _pairs(o['outline'] as List? ?? const []))
                  xy,
              ],
              details: [for (final d in o['details'] as List? ?? const []) '$d'],
            ),
        ],
      );
}

Iterable<Offset> _pairs(List v) sync* {
  for (var i = 0; i + 1 < v.length; i += 2) {
    yield Offset((v[i] as num).toDouble(), (v[i + 1] as num).toDouble());
  }
}

String wordKey(String language, String name) =>
    '$language:${name.trim().toLowerCase()}';

/// Saved words and scenes: `words.json` plus PNG and JPEG files in one
/// directory. The JSON is replaced atomically (written aside, then renamed)
/// and writes run one at a time.
class WordStore {
  WordStore._(this.dir, this._cards, this._scenes);

  final Directory dir;
  final Map<String, WordCard> _cards;
  final Map<String, Scene> _scenes;
  Future<void> _queue = Future.value();

  /// Opens the store in `getApplicationSupportDirectory()/words`, or [dir].
  static Future<WordStore> open([Directory? dir]) async {
    dir ??= Directory('${(await getApplicationSupportDirectory()).path}/words');
    await dir.create(recursive: true);
    final cards = <String, WordCard>{};
    final scenes = <String, Scene>{};
    final f = File('${dir.path}/words.json');
    if (await f.exists()) {
      final j = (jsonDecode(await f.readAsString()) as Map).cast<String, Object?>();
      for (final c in j['cards'] as List? ?? const []) {
        final card = WordCard.fromJson((c as Map).cast());
        cards[card.key] = card;
      }
      for (final s in j['scenes'] as List? ?? const []) {
        final scene = Scene.fromJson((s as Map).cast());
        scenes[scene.id] = scene;
      }
    }
    return WordStore._(dir, cards, scenes);
  }

  /// Saved words in [language], newest first.
  List<WordCard> cards(String language) => [
        for (final c in _cards.values)
          if (c.language == language) c,
      ]..sort((a, b) => b.added.compareTo(a.added));

  List<Scene> scenes(String language) => [
        for (final s in _scenes.values)
          if (s.language == language) s,
      ];

  /// How many words are saved, in every language.
  int get length => _cards.length;

  bool has(String language, String name) =>
      _cards.containsKey(wordKey(language, name));

  File file(String name) => File('${dir.path}/$name');

  /// Saves [object] from the frozen [jpeg] (identified by [photo]) in
  /// [language]: adds a cut-out to its card, up to [kMaxPictures] from
  /// different photos. The first save from a scan also keeps the scene with
  /// [sceneObjects].
  Future<WordCard> save({
    required String language,
    required String photo,
    required Uint8List jpeg,
    required MirageObject object,
    required List<MirageObject> sceneObjects,
    SavedTranslation? translation,
  }) =>
      _serial(() async {
        final key = wordKey(language, object.name);
        final sceneId = '$photo-$language';
        final now = DateTime.now();
        final card = _cards[key] ??
            WordCard(language: language, name: object.name, added: now, due: now);
        final wantsPicture = card.pictures.length < kMaxPictures &&
            !card.pictures.any((p) => p.photo == photo);
        final wantsScene = !_scenes.containsKey(sceneId);
        final newTranslation = translation != null &&
            jsonEncode(translation.toJson()) !=
                jsonEncode(card.translation?.toJson());
        if (!wantsPicture &&
            !wantsScene &&
            !newTranslation &&
            _cards.containsKey(key)) {
          return card;
        }
        if (translation != null) _translate(card, photo, translation);
        if (wantsPicture || wantsScene) {
          final cut = await makeCutout(jpeg, object.box, object.outline,
              withScene: wantsScene);
          final stamp = now.microsecondsSinceEpoch;
          if (wantsPicture) {
            final name = 'w$stamp.png';
            await file(name).writeAsBytes(cut.png, flush: true);
            card.pictures.add(WordPicture(
                file: name,
                photo: photo,
                details: object.details,
                translation: translation));
          }
          if (wantsScene) {
            final name = 's$stamp.jpg';
            await file(name).writeAsBytes(cut.scene!, flush: true);
            _scenes[sceneId] = Scene(
              id: sceneId,
              language: language,
              file: name,
              objects: sceneObjects,
              added: now,
            );
          }
        }
        _cards[key] = card;
        await _write();
        return card;
      });

  /// Adds the [translation] of a word saved from [photo] before it was known.
  /// Does nothing when the word was deleted meanwhile.
  Future<void> addTranslation({
    required String language,
    required String name,
    required String photo,
    required SavedTranslation translation,
  }) =>
      _serial(() async {
        final card = _cards[wordKey(language, name)];
        if (card == null) return;
        _translate(card, photo, translation);
        await _write();
      });

  /// Puts [translation] on [card] and on its picture from [photo], if any.
  void _translate(WordCard card, String photo, SavedTranslation translation) {
    card.translation = translation;
    final i = card.pictures.indexWhere((p) => p.photo == photo);
    if (i < 0) return;
    final p = card.pictures[i];
    card.pictures[i] = WordPicture(
      file: p.file,
      photo: p.photo,
      details: p.details,
      translation: translation,
    );
  }

  /// Removes a word and its cut-outs. Scenes stay for quizzes.
  Future<void> delete(WordCard card) => _serial(() async {
        if (_cards.remove(card.key) == null) return;
        try {
          await _write();
        } catch (_) {
          _cards[card.key] = card;
          rethrow;
        }
        for (final p in card.pictures) {
          try {
            await file(p.file).delete();
          } on FileSystemException {
            // Already gone.
          }
        }
      });

  Future<T> _serial<T>(Future<T> Function() task) {
    final result = _queue.then((_) => task());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _write() async {
    final tmp = file('words.json.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'version': 1,
        'cards': [for (final c in _cards.values) c.toJson()],
        'scenes': [for (final s in _scenes.values) s.toJson()],
      }),
      flush: true,
    );
    await tmp.rename('${dir.path}/words.json');
  }
}
