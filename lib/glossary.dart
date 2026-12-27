import 'dart:convert';
import 'dart:io' show gzip;

// Plain Dart (no Flutter), so tool/benchmark/rules.dart can run the app's
// own rules; lib/glossary_assets.dart loads it from the app's assets.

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

/// Which step of the chain gave a translation: the word's own row, its
/// plural's word, its head ("≈"), the English stand-in ("EN"), or nothing
/// (only "Look up"). [scan] is the second scan's name (lib/translation.dart).
enum Level { exact, base, head, en, lookup, scan }

/// How sense words and scan names are compared: lowercase, no leading
/// article, single spaces. tool/glossary/build.py's norm() is the same.
String norm(String text) => text
    .trim()
    .toLowerCase()
    .replaceFirst(
      RegExp(r"^(a|an|the|der|die|das|le|la|les|l'|o|a|os|as)\s+"),
      '',
    )
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .join(' ');

/// One learning language's offline dictionary: each Wiktionary noun with
/// one checked translation per main language, built by
/// tool/glossary/build.py into assets/glossary/<code>.tsv.gz.
///
/// The word card looks up the exact name Mirage gave, so the same word
/// always gets the same translation, with no model and no network. Review
/// and the quiz can use [translate] too and hide the result until revealed.
class Glossary {
  Glossary._(
    this.language,
    this._columns,
    this._rows,
    this._forms,
    this._senses,
  );

  /// The learning language's code (`de`…).
  final String language;

  /// The main languages, in the order of each row's cells.
  final List<String> _columns;

  /// Word → its cells, tab-separated (split on lookup, to keep memory low).
  final Map<String, String> _rows;

  /// Plural → word (Böden → Boden).
  final Map<String, String> _forms;

  /// Word → its other Wiktionary sense words, `|`-separated (Boden →
  /// ground|soil|…|attic): what a second scan's name may agree with.
  final Map<String, String> _senses;

  /// Languages whose compounds put the head last, so that the end of an
  /// unknown word can stand for it (Toilettenpapierrolle → Rolle).
  static const _compounding = {'de', 'nl'};

  /// Languages whose phrases put the head noun last (wooden door); in the
  /// others it comes first (porte en bois, lampa sufitowa).
  static const _headLast = {'de', 'nl', 'en'};

  /// Reads the gzipped asset.
  factory Glossary.decode(String language, List<int> gz) =>
      Glossary.parse(language, utf8.decode(gzip.decode(gz)));

  /// Reads the TSV: a `#` header naming the main languages, one row per
  /// word, `=form<TAB>word` lines for plurals and `~word<TAB>a|b|c` lines
  /// for a word's other sense words.
  factory Glossary.parse(String language, String tsv) {
    final lines = const LineSplitter().convert(tsv);
    final columns = lines.first.split('\t').skip(1).toList();
    final rows = <String, String>{},
        forms = <String, String>{},
        senses = <String, String>{};
    for (final line in lines.skip(1)) {
      final tab = line.indexOf('\t');
      if (tab <= 0) continue;
      if (line.startsWith('=')) {
        forms[line.substring(1, tab)] = line.substring(tab + 1);
      } else if (line.startsWith('~')) {
        senses[line.substring(1, tab)] = line.substring(tab + 1);
      } else {
        rows[line.substring(0, tab)] = line.substring(tab + 1);
      }
    }
    return Glossary._(language, columns, rows, forms, senses);
  }

  /// [word] (as Mirage wrote it) in the main language [into]: its own
  /// entry, its plural's word, or else its head (a compound's last part, a
  /// phrase's head noun), marked [Translation.partial]. Without a word in
  /// [into], the English meaning, marked [Translation.english]. Null when
  /// the glossary has nothing; never a guess.
  Translation? translate(String word, String into) => lookup(word, into).$1;

  /// [translate], and the [Level] it ended at.
  (Translation?, Level) lookup(String word, String into) {
    final w = _clean(word);
    if (w.isEmpty) return (null, Level.lookup);
    final (cells, level) = switch (_row(w)) {
      (final key, final viaForm)? => (
        _rows[key]!.split('\t'),
        viaForm ? Level.base : Level.exact,
      ),
      null => (_head(w), Level.head),
    };
    if (cells == null) return (null, Level.lookup);
    return _pick(cells, into, level);
  }

  /// Every English word [word] may mean: its Wiktionary senses' words and
  /// the glossary's own English (also through its head). For English, the
  /// word itself. The second scan's referee (lib/translation.dart).
  Set<String> senses(String word) {
    final w = _clean(word);
    if (language == 'en') return {norm(w)};
    final extra = _senses[_row(w)?.$1];
    return {
      if (extra != null) ...extra.split('|'),
      if (translate(w, 'en') case final en?) norm(en.text),
    };
  }

  static String _clean(String word) =>
      word.trim().replaceAll(RegExp(r'\s+'), ' ');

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

  List<String>? _cells(String w) => switch (_row(w)) {
    (final key, _)? => _rows[key]!.split('\t'),
    null => null,
  };

  /// The row key for [w] and whether it came through a plural: as written,
  /// capitalised (Mirage sometimes writes German nouns in lowercase) or
  /// lowercased, each also through its plural.
  (String, bool)? _row(String w) {
    final variants = {w, w[0].toUpperCase() + w.substring(1), w.toLowerCase()};
    for (final v in variants) {
      if (_rows.containsKey(v)) return (v, false);
      final lemma = _forms[v];
      if (lemma != null && _rows.containsKey(lemma)) return (lemma, true);
    }
    return null;
  }

  (Translation?, Level) _pick(List<String> cells, String into, Level level) {
    String cell(String code) {
      final i = _columns.indexOf(code);
      return i >= 0 && i < cells.length ? cells[i] : '';
    }

    final partial = level == Level.head;
    final main = cell(into);
    if (main.isNotEmpty) return (Translation(main, partial: partial), level);
    final en = cell('en');
    if (en.isNotEmpty && into != 'en') {
      return (Translation(en, english: true, partial: partial), Level.en);
    }
    return (null, Level.lookup);
  }
}

/// [word]'s page on the English Wiktionary, at its [languageName] section
/// ("German"): "Look up" opens it in the browser.
Uri wiktionaryUrl(String word, String languageName) => Uri.https(
  'en.wiktionary.org',
  '/wiki/${word.trim().replaceAll(' ', '_')}',
).replace(fragment: languageName);
