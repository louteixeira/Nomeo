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
const glossaryRelease = 'glossary-20261227';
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
    ('de', 'a20de7e96d0e9d33d0fe889a6f60f7284fe47a6b0e9698555d1f77045c90e331'),
    ('en', '0522b7d21fef1862732c700fc49b300a9cce04330fffbb331818b2ccee40632c'),
    ('es', '23dfa3f4ae60265b121365552802fe43305c72846ed1bd03e84a1622c2177833'),
    ('fr', 'ae3de6f2674c1c4273a31539a272c1cf71d702b0880b555efcf803ac6ad9790f'),
    ('it', '5d623f93a762dcc2a13c8fd9c8dd09d5478a4bb9baa49f90e2e5858cebffa6df'),
    ('nl', '77567bea3a893921b9e148f98bede8e7e435bf4f1d133bf5b438dae779a10508'),
    ('pl', 'b0202fb4f7981e270ceddd0da5544b44a833302992dc23fe77af6f664a0c84d9'),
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
