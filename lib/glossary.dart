import 'dart:convert';
import 'dart:io' show gzip;

// Plain Dart (no Flutter), so the (local) translation benchmark can run the
// app's own rules; lib/glossary_assets.dart loads it from the app's assets.

/// How English words are compared: lowercase, no article, no spaces or
/// hyphens (street light = streetlight). tool/glossary/build.py's key() is
/// the same.
String key(String text) => text
    .trim()
    .toLowerCase()
    .replaceFirst(RegExp(r'^(a|an|the|any|some)\s+'), '')
    .replaceAll(RegExp(r'[\s-]'), '');

/// One language's nouns and everything each may mean, from Wiktionary as it
/// is, built by tool/glossary/build.py into assets/glossary/<code>.tsv.gz.
/// It doesn't translate; it tells whether two words mean the same
/// ([sameMeaning]).
class Glossary {
  Glossary._(this.language, this._meanings, this._plurals);

  /// The language's code (`de`…).
  final String language;

  /// Noun → its meanings, `|`-separated: English words, and `#n` for the
  /// translation tables that list it.
  final Map<String, String> _meanings;

  /// Plural → noun (Böden → Boden).
  final Map<String, String> _plurals;

  /// Reads the gzipped asset.
  factory Glossary.decode(String language, List<int> gz) =>
      Glossary.parse(language, utf8.decode(gzip.decode(gz)));

  /// Reads the TSV: `word<TAB>meaning|meaning` lines, and `=plural<TAB>word`
  /// lines.
  factory Glossary.parse(String language, String tsv) {
    final meanings = <String, String>{}, plurals = <String, String>{};
    for (final line in const LineSplitter().convert(tsv)) {
      final tab = line.indexOf('\t');
      if (tab <= 0) continue;
      final value = line.substring(tab + 1);
      if (line.startsWith('=')) {
        plurals[line.substring(1, tab)] = value;
      } else {
        meanings[line.substring(0, tab)] = value;
      }
    }
    return Glossary._(language, meanings, plurals);
  }

  /// What [word] may mean, as a word of its own and as a plural: jumelles is
  /// one pair of binoculars, or twin sisters. As written, capitalised (Mirage
  /// sometimes writes German nouns in lowercase) or lowercased.
  ({Set<String> one, Set<String> many}) meanings(String word) {
    final w = word.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (w.isEmpty) return (one: const {}, many: const {});
    Set<String> of(String? noun) => {...?_meanings[noun]?.split('|')};
    for (final v in {w, w[0].toUpperCase() + w.substring(1), w.toLowerCase()}) {
      final one = of(v), many = of(_plurals[v]);
      if (one.isNotEmpty || many.isNotEmpty) return (one: one, many: many);
    }
    // An English word means itself, listed or not.
    return (one: {if (language == 'en') key(w)}, many: const {});
  }
}

/// Whether [a] (a word of [from]) and [b] (of [to]) share a meaning in
/// Wiktionary, both as singulars or both as plurals: baskets is Turnschuhe,
/// not Turnschuh.
bool sameMeaning(Glossary from, String a, Glossary to, String b) {
  final x = from.meanings(a), y = to.meanings(b);
  return x.one.any(y.one.contains) || x.many.any(y.many.contains);
}

/// [word]'s page on the English Wiktionary, at its [languageName] section
/// ("German"): "Look up" opens it in the browser.
Uri wiktionaryUrl(String word, String languageName) => Uri.https(
  'en.wiktionary.org',
  '/wiki/${word.trim().replaceAll(' ', '_')}',
).replace(fragment: languageName);
