// The app's own translation rules (lib/translation.dart), run on the
// benchmark's cached scans, so the benchmark scores exactly what the word
// card would show.
//
//   dart run tool/benchmark/rules.dart <glossary dir> < jobs.jsonl > answers.jsonl
//
// Each input line: {"learn", "into", "word", "bbox": [x1,y1,x2,y2],
// "second": [{"name", "bbox"}]} (boxes on any one scale). Each output line,
// in order: {"A": [text, level], "B": [text, level], "B_name", "B_agree"},
// level being exact | base | head | en | lookup | scan, text null for none.
import 'dart:convert';
import 'dart:io';

import 'package:nomeo/glossary.dart';
import 'package:nomeo/translation.dart';

Box _box(List b) => (
  left: (b[0] as num).toDouble(),
  top: (b[1] as num).toDouble(),
  right: (b[2] as num).toDouble(),
  bottom: (b[3] as num).toDouble(),
);

List<Object?> _answer(Translation? t, Level level) => [t?.text, level.name];

Future<void> main(List<String> args) async {
  final dir = args.single;
  final glossaries = <String, Glossary>{};
  Glossary glossary(String code) => glossaries[code] ??= Glossary.decode(
    code,
    File('$dir/$code.tsv.gz').readAsBytesSync(),
  );
  final out = StringBuffer();
  await for (final line
      in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    if (line.trim().isEmpty) continue;
    final j = jsonDecode(line) as Map<String, dynamic>;
    final learn = glossary(j['learn'] as String);
    final into = j['into'] as String;
    final main = into == 'en' ? null : glossary(into);
    final word = j['word'] as String;
    final box = _box(j['bbox'] as List);
    final second = [
      for (final o in j['second'] as List)
        (name: o['name'] as String, box: _box(o['bbox'] as List)),
    ];
    final (a, aLevel) = learn.lookup(word, into);
    final b = chooseTranslation(
      learn: learn,
      main: main,
      into: into,
      word: word,
      box: box,
      second: second,
    );
    out.writeln(
      jsonEncode({
        'A': _answer(a, aLevel),
        'B': _answer(b.translation, b.level),
        'B_name': b.scanName,
        'B_agree': b.agreed,
      }),
    );
  }
  stdout.write(out);
}
