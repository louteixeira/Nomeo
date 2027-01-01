import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

import '../engine/cutout.dart';
import '../engine/mirage_result.dart';

/// Pictures kept per word: a few photos carry the meaning better than one.
const int kMaxPictures = 3;

/// Days until a word is due again, by the box a review puts it in (1 to 6).
const List<int> kBoxDays = [1, 3, 7, 14, 30, 60];

/// One cut-out of a word, from one photo.
class WordPicture {
  const WordPicture({
    required this.file,
    required this.photo,
    this.details = const [],
    this.translation,
    this.object,
  });

  /// PNG file name inside the store's directory.
  final String file;

  /// Which photo it was cut from; a word keeps one picture per photo.
  final String photo;

  /// Mirage's detail words for the object in that photo.
  final List<String> details;

  /// What the word card showed for it in that photo, when anything.
  final SavedTranslation? translation;

  /// The object's name in the photo's [Scene], once the word was changed.
  /// Null while it still is the card's name.
  final String? object;

  Map<String, Object?> toJson() => {
        'file': file,
        'photo': photo,
        'details': details,
        if (translation case final t?) 'translation': t.toJson(),
        'object': ?object,
      };

  factory WordPicture.fromJson(Map<String, Object?> j) => WordPicture(
        file: j['file'] as String,
        photo: j['photo'] as String,
        details: [for (final d in j['details'] as List? ?? const []) '$d'],
        translation: switch (j['translation']) {
          final Map t => SavedTranslation.fromJson(t.cast()),
          _ => null,
        },
        object: j['object'] as String?,
      );
}

/// The translation a word card showed when the word was saved: its text and the
/// language it is in.
class SavedTranslation {
  const SavedTranslation({required this.text, required this.language});

  final String text;
  final String language;

  Map<String, Object?> toJson() => {'text': text, 'language': language};

  factory SavedTranslation.fromJson(Map<String, Object?> j) => SavedTranslation(
        text: j['text'] as String,
        language: j['language'] as String,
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

  /// The word as Mirage first wrote it, or as the person changed it.
  final String name;
  final DateTime added;

  /// Review state for spaced repetition: the box, and when it is next due.
  int box;
  DateTime due;

  final List<WordPicture> pictures;

  /// The translation shown the last time the word was saved.
  SavedTranslation? translation;

  String get key => wordKey(language, name);

  /// Never reviewed: [WordStore.save] makes a word due the moment it is added,
  /// and a review moves that to the start of a day.
  bool get isNew => due == added;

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

/// A word in the photo it was saved from: the picture, its photo and the
/// object on it.
typedef WordInPhoto = ({WordPicture picture, Scene scene, MirageObject object});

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

  /// The clock, which tests set.
  @visibleForTesting
  DateTime Function() now = DateTime.now;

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

  /// The words to review in [language], in the order to ask them: those
  /// reviewed before (longest due first), then new ones (oldest first), so a
  /// missed word doesn't wait behind every new one. Words without any picture
  /// left can't be asked.
  List<WordCard> due(String language) {
    final t = now();
    return [
      for (final c in _cards.values)
        if (c.language == language &&
            (c.isNew || !c.due.isAfter(t)) &&
            _hasPicture(c))
          c,
    ]..sort((a, b) => a.isNew == b.isNew
        ? a.due.compareTo(b.due)
        : (a.isNew ? 1 : -1));
  }

  /// When the next words in [language] that aren't due yet come back: in how
  /// many days, and how many of them that day. Null when there are none.
  ({int days, int words})? nextDue(String language) {
    final t = now();
    final later = [
      for (final c in _cards.values)
        if (c.language == language &&
            !c.isNew &&
            c.due.isAfter(t) &&
            _hasPicture(c))
          // In UTC every day has 24 hours.
          DateTime.utc(c.due.year, c.due.month, c.due.day)
              .difference(DateTime.utc(t.year, t.month, t.day))
              .inDays,
    ];
    if (later.isEmpty) return null;
    final days = later.reduce(math.min);
    return (days: days, words: later.where((d) => d == days).length);
  }

  bool _hasPicture(WordCard card) =>
      cutout(card) != null || inPhoto(card) != null;

  /// [card]'s first picture whose photo is still there with its object on it.
  WordInPhoto? inPhoto(WordCard card) {
    for (final p in card.pictures) {
      final scene = _scenes['${p.photo}-${card.language}'];
      if (scene == null || !_readable(scene.file)) continue;
      final key = wordKey(card.language, p.object ?? card.name);
      for (final o in scene.objects) {
        if (wordKey(card.language, o.name) == key) {
          return (picture: p, scene: scene, object: o);
        }
      }
    }
    return null;
  }

  /// [card]'s first picture whose cut-out is still there.
  WordPicture? cutout(WordCard card) {
    for (final p in card.pictures) {
      if (_readable(p.file)) return p;
    }
    return null;
  }

  bool _readable(String name) => file(name).statSync().size > 0;

  /// How many words are saved, in every language.
  int get length => _cards.length;

  bool has(String language, String name) =>
      _cards.containsKey(wordKey(language, name));

  /// [card] as it is stored now; null once it was deleted or changed into
  /// another word.
  WordCard? current(WordCard card) => _cards[card.key];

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
        final now = this.now();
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
      object: p.object,
    );
  }

  /// Notes that the person [knew] the word or missed it. Known: one box up,
  /// so it comes back later each time. Missed: back to box 1, due tomorrow.
  /// Does nothing when the word was deleted meanwhile.
  Future<void> review(WordCard card, {required bool knew}) =>
      _serial(() async {
        final c = _cards[card.key];
        if (c == null) return;
        final (box, due) = (c.box, c.due);
        c.box = knew ? math.min(box + 1, kBoxDays.length) : 1;
        c.due = _dayIn(kBoxDays[c.box - 1]);
        try {
          await _write();
        } catch (_) {
          c
            ..box = box
            ..due = due;
          rethrow;
        }
      });

  /// The start of the local day [days] from today. Not by adding hours: days
  /// when the clock changes have 23 or 25.
  DateTime _dayIn(int days) {
    final t = now();
    return DateTime(t.year, t.month, t.day + days);
  }

  /// Changes a word that was named wrongly to [name]. It keeps its pictures,
  /// loses its translations (they were the other word's) and is due tomorrow.
  /// When [name] is saved already, that word stays as it is and takes the
  /// pictures it has room for.
  Future<void> rename(WordCard card, String name) => _serial(() async {
        name = name.trim();
        final old = _cards[card.key];
        if (old == null || name.isEmpty) return;
        final same = _cards[wordKey(old.language, name)];
        final into = identical(same, old) ? null : same;
        final pictures = [...?into?.pictures];
        final left = <WordPicture>[];
        for (final p in old.pictures) {
          final fits = into == null ||
              pictures.length < kMaxPictures &&
                  !pictures.any((q) => q.photo == p.photo);
          (fits ? pictures : left).add(WordPicture(
            file: p.file,
            photo: p.photo,
            details: p.details,
            object: p.object ?? old.name,
          ));
        }
        final renamed = WordCard(
          language: old.language,
          name: into?.name ?? name,
          added: into?.added ?? old.added,
          due: into?.due ?? _dayIn(1),
          box: into?.box ?? 1,
          translation: into?.translation,
          pictures: pictures,
        );
        _cards.remove(old.key);
        _cards[renamed.key] = renamed;
        try {
          await _write();
        } catch (_) {
          _cards.remove(renamed.key);
          _cards[old.key] = old;
          if (into != null) _cards[into.key] = into;
          rethrow;
        }
        await _deleteFiles(left);
      });

  /// Removes a word and its cut-outs. Scenes stay for quizzes.
  Future<void> delete(WordCard card) => _serial(() async {
        final c = _cards.remove(card.key);
        if (c == null) return;
        try {
          await _write();
        } catch (_) {
          _cards[c.key] = c;
          rethrow;
        }
        await _deleteFiles(c.pictures);
      });

  Future<void> _deleteFiles(List<WordPicture> pictures) async {
    for (final p in pictures) {
      try {
        await file(p.file).delete();
      } on FileSystemException {
        // Already gone.
      }
    }
  }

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
