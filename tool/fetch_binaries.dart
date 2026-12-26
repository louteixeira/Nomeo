// Downloads the files the app needs but git doesn't keep: the Cactus engine
// (prebuilt static libraries + header), the Mirage model and the offline
// glossaries (tool/glossary/, Wiktionary data under CC BY-SA 4.0).
//
//   dart run tool/fetch_binaries.dart
//
// Every file is pinned to a Hugging Face revision and a sha256. A file that is
// already present with the right checksum is skipped; a download that doesn't
// match is refused. To upgrade, change the revision/version and checksums
// below (Cactus lists them in releases/<version>/manifest.json).
import 'dart:io';

import 'package:crypto/crypto.dart';

const cactusVersion = '4.2.2';
const cactusRevision = 'd5ad8824d2f5305114f9b2eceb1e7c682b4edfc1';
const mirageRevision = '3d03cee88c0acbe4e71b94b567ab14e6e55f40c9';

const _cactus =
    'https://huggingface.co/Cactus-Compute/cactus/resolve/'
    '$cactusRevision/releases/$cactusVersion';
const _mirage =
    'https://huggingface.co/Cactus-Compute/mirage/resolve/$mirageRevision';

/// A GitHub Release of this repository holding the glossaries built by
/// tool/glossary/build.py (see tool/glossary/README.md to publish a new one).
const glossaryRelease = 'glossary-20261226b';
const _glossary =
    'https://github.com/louteixeira/Nomeo/releases/download/'
    '$glossaryRelease';

const _header =
    '79d1afac0ae2945590b55253de71a69c4e8ac79bd4e7d5d53bafd4ece36bab1b';

/// Local path → (url, sha256).
final files = <String, (String, String)>{
  'native/android-arm64/libcactus.a': (
    '$_cactus/android-arm64/libcactus.a',
    'c46f6455475f7af2c03490ad4f2723f5fe928c90096e1b23aaec4b00493b59ea',
  ),
  'native/android-arm64/cactus.h': ('$_cactus/android-arm64/cactus.h', _header),
  'native/ios-arm64/libcactus.a': (
    '$_cactus/ios-arm64/libcactus.a',
    'af29815a0518dfe1ec792dfc99fcadc8dc64eb2ba7d2648648f58b8d5d6324a4',
  ),
  'native/ios-arm64/cactus.h': ('$_cactus/ios-arm64/cactus.h', _header),
  'assets/mirage.cact': (
    '$_mirage/mirage.cact',
    '4249a0f7515272ff76b9414bec17d7e7daf84b15b66c7fb4f17fce1e66f9f237',
  ),
  for (final (lang, sha) in const [
    ('de', 'c93bbd64c95f598d6dbcf586d4df8386f0bc5381ebfc10da97e2b77ac954e646'),
    ('en', '0522b7d21fef1862732c700fc49b300a9cce04330fffbb331818b2ccee40632c'),
    ('es', '57a9f791bb8fb818ea509bda4424f595e35ac1b08ea7b733f3809fde98452253'),
    ('fr', '3288ea3e14d49445ad8fa981a87341ce2a0de75c78fecffe0757d1e58e5a34d3'),
    ('it', 'b6d3a832082840d1e173c9cc9d582dbef51ab7f4c35cb03dd0e9d9db7c88a992'),
    ('nl', 'ca6e762e6700270ad0a4f9b3bb7e7291dfa0dbe21121a45da6a7234926a69a56'),
    ('pl', '72ac7bc13a7c2f2867bd3dd11b4ea16d8051599279a539a05abaaef3d086b7d4'),
  ])
    'assets/glossary/$lang.tsv.gz': ('$_glossary/$lang.tsv.gz', sha),
};

Future<void> main() async {
  // Run from anywhere: paths are relative to the project root.
  Directory.current = File.fromUri(Platform.script).parent.parent;
  final client = HttpClient();
  var failed = false;
  try {
    for (final MapEntry(key: path, value: (url, sha)) in files.entries) {
      final file = File(path);
      if (file.existsSync() && await _sha256(file) == sha) {
        stdout.writeln('ok        $path');
        continue;
      }
      stdout.writeln('download  $path');
      final part = File('$path.part');
      try {
        part.parent.createSync(recursive: true);
        final response = await (await client.getUrl(Uri.parse(url))).close();
        if (response.statusCode != 200) {
          throw HttpException(
            'HTTP ${response.statusCode}',
            uri: Uri.parse(url),
          );
        }
        await response.pipe(part.openWrite());
        final got = await _sha256(part);
        if (got != sha) throw StateError('checksum mismatch: got $got');
        part.renameSync(path);
      } catch (e) {
        if (part.existsSync()) part.deleteSync();
        stderr.writeln('  failed: $e');
        failed = true;
      }
    }
  } finally {
    client.close();
  }
  if (failed) {
    stderr.writeln('Some files are missing; the app will not build.');
    exitCode = 1;
  }
}

Future<String> _sha256(File f) async =>
    (await sha256.bind(f.openRead()).first).toString();
