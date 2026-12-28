import 'dart:convert';
import 'dart:io' show gzip;

// Plain Dart (no Flutter), so the (local) translation benchmark can run the app's
// own rules; lib/glossary_assets.dart loads it from the app's assets.

/// What a word means in the reader's main language, from the glossary.
class Translation {
  const Translation(this.text, {this.english = false});

  final String text;

  /// No word in the main language: [text] is the English meaning, shown
  /// marked "EN".
  final bool english;

  @override
  bool operator ==(Object other) =>
      other is Translation &&
      other.text == text &&
      other.english == english;

  @override
  int get hashCode => Object.hash(text, english);

  @override
  String toString() => 'Translation($text${english ? ', EN' : ''})';
}

/// Which step of the chain gave a translation: the word's own row, the plural
/// of its singular's translation, the English stand-in ("EN"), or nothing
/// (only "Look up"). [scan] is the second scan's name (lib/translation.dart).
enum Level { exact, base, en, lookup, scan }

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

  /// Per plural asked for: [plural]'s answer.
  final _plurals = <String, String?>{};

  /// Nouns that keep their form in the plural (Rahmen, tapis, paraguas,
  /// scissors, caffè), by their ending. Only asked for a known word whose
  /// plural Wiktionary doesn't list; other languages have no such rule.
  static final _invariant = {
    'de': RegExp(r'(chen|lein|el|en|er)$'),
    'fr': RegExp(r'[sxz]$'),
    'es': RegExp(r's$'),
    'en': RegExp(r'[^s]s$'),
    'it': RegExp(r'[^aeiou]$'),
  };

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

  /// [word] (as Mirage wrote it) in the main language [into]. Strict: the
  /// whole word or nothing, never only its head (tapis vert is no Teppich),
  /// and a plural only as a plural (baskets → Turnschuhe, never Turnschuh),
  /// which takes [main], the glossary of [into]. Without a word in [into],
  /// the English meaning, marked [Translation.english]. Null when the
  /// glossary has nothing; never a guess.
  Translation? translate(String word, String into, [Glossary? main]) =>
      lookup(word, into, main).$1;

  /// [translate], and the [Level] it ended at.
  (Translation?, Level) lookup(String word, String into, [Glossary? main]) {
    const none = (null, Level.lookup);
    final row = _row(_clean(word));
    if (row == null) return none;
    final text = _cell(row.$1, into);
    if (row.$2) {
      final many = text.isEmpty ? null : main?.plural(text);
      return many == null ? none : (Translation(many), Level.base);
    }
    if (text.isNotEmpty) return (Translation(text), Level.exact);
    final en = _cell(row.$1, 'en');
    return en.isEmpty ? none : (Translation(en, english: true), Level.en);
  }

  /// The singular of [word], or [word] itself; null when it isn't known.
  String? lemma(String word) => _row(_clean(word))?.$1;

  /// Whether [word] is the plural of a known word.
  bool isPlural(String word) => _row(_clean(word))?.$2 ?? false;

  /// The English of [word]'s singular; null when there is none.
  String? english(String word) {
    final row = _row(_clean(word));
    final en = row == null ? '' : _cell(row.$1, 'en');
    return en.isEmpty ? null : en;
  }

  /// The plural of [word], a word of [language]; null when it isn't known
  /// for sure (none or several listed).
  String? plural(String word) => _plurals.putIfAbsent(word, () {
    if (!_rows.containsKey(word)) return _forms.containsKey(word) ? word : null;
    var listed = [
      for (final f in _forms.entries)
        if (f.value == word) f.key,
    ];
    // Wiktionary lists the German dative too: Turnschuhe, Turnschuhen.
    if (language == 'de') {
      final all = listed.toSet();
      listed = [
        for (final f in listed)
          if (!(f.endsWith('n') && all.contains(f.substring(0, f.length - 1))))
            f,
      ];
    }
    // And for some Polish words every case: obrazy, obrazach, obrazami…
    if (language == 'pl' && listed.length > 1) {
      listed.removeWhere((f) => RegExp(r'(ach|ami|om|ów)$').hasMatch(f));
    }
    if (listed.length == 1) {
      // Only "Hügeln" listed: the dative of Hügel, or a plural like
      // Kartoffeln? Wiktionary's list doesn't say.
      final dative =
          language == 'de' &&
          RegExp(r'(el|er|^Ge.+e)$').hasMatch(word) &&
          listed.single == '${word}n';
      return dative ? null : listed.single;
    }
    if (listed.isEmpty) {
      return (_invariant[language]?.hasMatch(word) ?? false) ? word : null;
    }
    // Old or female forms next to the regular one: documens, monas.
    if (const {'en', 'fr', 'es'}.contains(language)) {
      for (final regular in ['${word}s', '${word}es']) {
        if (listed.contains(regular)) return regular;
      }
    }
    return null;
  });

  /// Every English word [word]'s singular may mean: its Wiktionary senses'
  /// words and the glossary's own English. For English, the word itself.
  /// The second scan's referee (lib/translation.dart).
  Set<String> senses(String word) {
    final w = lemma(word);
    if (language == 'en') return {norm(w ?? word)};
    final extra = _senses[w];
    return {
      if (extra != null) ...extra.split('|'),
      if (english(word) case final en?) norm(en),
    };
  }

  static String _clean(String word) =>
      word.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// The row key for [w] and whether it came through a plural: as written,
  /// capitalised (Mirage sometimes writes German nouns in lowercase) or
  /// lowercased, each also through its plural.
  (String, bool)? _row(String w) {
    if (w.isEmpty) return null;
    final variants = {w, w[0].toUpperCase() + w.substring(1), w.toLowerCase()};
    for (final v in variants) {
      if (_rows.containsKey(v)) return (v, false);
      final lemma = _forms[v];
      if (lemma != null && _rows.containsKey(lemma)) return (lemma, true);
    }
    return null;
  }

  /// The cell of row [key] in the language [code]; empty when it has none.
  String _cell(String key, String code) {
    final i = _columns.indexOf(code);
    if (i < 0) return '';
    final cells = _rows[key]!.split('\t');
    return i < cells.length ? cells[i] : '';
  }
}

/// [word]'s page on the English Wiktionary, at its [languageName] section
/// ("German"): "Look up" opens it in the browser.
Uri wiktionaryUrl(String word, String languageName) => Uri.https(
  'en.wiktionary.org',
  '/wiki/${word.trim().replaceAll(' ', '_')}',
).replace(fragment: languageName);
