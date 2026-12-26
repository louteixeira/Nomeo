import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';

import 'package:flutter/services.dart';

/// What a word means in the reader's main language, from the glossary.
class Translation {
  const Translation(this.text, {this.english = false, this.partial = false});

  final String text;

  /// No word in the main language: [text] is the English meaning, shown
  /// marked "EN".
  final bool english;

  /// Only part of the name was found: a compound's last part
  /// (Toilettenpapierrolle → Rolle) or a phrase's head noun (porte en bois
  /// → porte). The card shows it as "≈ …".
  final bool partial;

  @override
  bool operator ==(Object other) =>
      other is Translation &&
      other.text == text &&
      other.english == english &&
      other.partial == partial;

  @override
  int get hashCode => Object.hash(text, english, partial);

  @override
  String toString() =>
      'Translation($text${english ? ', EN' : ''}${partial ? ', partial' : ''})';
}

/// One learning language's offline dictionary: each Wiktionary noun with
/// one checked translation per main language, built by
/// tool/glossary/build.py into assets/glossary/<code>.tsv.gz.
///
/// The word card looks up the exact name Mirage gave, so the same word
/// always gets the same translation, with no model and no network. Review
/// and the quiz can use [translate] too and hide the result until revealed.
class Glossary {
  Glossary._(this.language, this._columns, this._rows, this._forms);

  /// The learning language's code (`de`…).
  final String language;

  /// The main languages, in the order of each row's cells.
  final List<String> _columns;

  /// Word → its cells, tab-separated (split on lookup, to keep memory low).
  final Map<String, String> _rows;

  /// Plural → word (Böden → Boden).
  final Map<String, String> _forms;

  /// Languages whose compounds put the head last, so that the end of an
  /// unknown word can stand for it (Toilettenpapierrolle → Rolle).
  static const _compounding = {'de', 'nl'};

  /// Languages whose phrases put the head noun last (wooden door); in the
  /// others it comes first (porte en bois, lampa sufitowa).
  static const _headLast = {'de', 'nl', 'en'};

  static final _cache = <String, Future<Glossary>>{};

  /// The glossary for [language], read once from the app's assets in the
  /// background and kept.
  static Future<Glossary> load(String language) => _cache[language] ??= () async {
    final data = await rootBundle.load('assets/glossary/$language.tsv.gz');
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    return Isolate.run(() => Glossary.decode(language, bytes));
  }();

  /// Reads the gzipped asset.
  factory Glossary.decode(String language, List<int> gz) =>
      Glossary.parse(language, utf8.decode(gzip.decode(gz)));

  /// Reads the TSV: a `#` header naming the main languages, one row per
  /// word, and `=form<TAB>word` lines for plurals.
  factory Glossary.parse(String language, String tsv) {
    final lines = const LineSplitter().convert(tsv);
    final columns = lines.first.split('\t').skip(1).toList();
    final rows = <String, String>{}, forms = <String, String>{};
    for (final line in lines.skip(1)) {
      final tab = line.indexOf('\t');
      if (tab <= 0) continue;
      if (line.startsWith('=')) {
        forms[line.substring(1, tab)] = line.substring(tab + 1);
      } else {
        rows[line.substring(0, tab)] = line.substring(tab + 1);
      }
    }
    return Glossary._(language, columns, rows, forms);
  }

  /// [word] (as Mirage wrote it) in the main language [into]: its own
  /// entry, its plural's word, or else its head (a compound's last part, a
  /// phrase's head noun), marked [Translation.partial]. Without a word in
  /// [into], the English meaning, marked [Translation.english]. Null when
  /// the glossary has nothing; never a guess.
  Translation? translate(String word, String into) {
    final w = word.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (w.isEmpty) return null;
    if (_cells(w) case final cells?) return _pick(cells, into, partial: false);
    final head = _head(w);
    return head == null ? null : _pick(head, into, partial: true);
  }

  /// The row of [w]'s longest known head: for a phrase, its words from the
  /// head side (toilet paper roll → paper roll → roll; rolka papieru
  /// toaletowego → rolka), then for Polish, whose adjectives may come
  /// first, from the other side (drewniane drzwi → drzwi); for a compound,
  /// its longest known ending of at least 3 letters (Papierrolle, Rolle).
  List<String>? _head(String w) {
    final words = w.split(' ');
    if (words.length > 1) {
      final last = _headLast.contains(language);
      for (final fromEnd in [last, if (language == 'pl') !last]) {
        for (var n = words.length - 1; n >= 1; n--) {
          final part = fromEnd
              ? words.sublist(words.length - n)
              : words.sublist(0, n);
          if (_cells(part.join(' ')) case final cells?) return cells;
        }
      }
      return _compounding.contains(language) ? _head(words.last) : null;
    }
    if (_compounding.contains(language)) {
      for (var i = 2; i <= w.length - 3; i++) {
        final tail = w.substring(i);
        final cells = _cells(tail[0].toUpperCase() + tail.substring(1));
        if (cells != null) return cells;
      }
    }
    return null;
  }

  /// The row for [w]: as written, capitalised (Mirage sometimes writes
  /// German nouns in lowercase) or lowercased, or through its plural.
  List<String>? _cells(String w) {
    final variants = {
      w,
      w[0].toUpperCase() + w.substring(1),
      w.toLowerCase(),
    };
    for (final v in variants) {
      final row = _rows[v] ?? _rows[_forms[v]];
      if (row != null) return row.split('\t');
    }
    return null;
  }

  Translation? _pick(List<String> cells, String into, {required bool partial}) {
    String cell(String code) {
      final i = _columns.indexOf(code);
      return i >= 0 && i < cells.length ? cells[i] : '';
    }

    final main = cell(into);
    if (main.isNotEmpty) return Translation(main, partial: partial);
    final en = cell('en');
    if (en.isNotEmpty && into != 'en') {
      return Translation(en, english: true, partial: partial);
    }
    return null;
  }
}

/// [word]'s page on the English Wiktionary, at its [languageName] section
/// ("German"): "Look up" opens it in the browser.
Uri wiktionaryUrl(String word, String languageName) => Uri.https(
  'en.wiktionary.org',
  '/wiki/${word.trim().replaceAll(' ', '_')}',
).replace(fragment: languageName);
