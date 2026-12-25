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
const glossaryRelease = 'glossary-20261220';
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
    ('de', '46cb995fb682ef10b9ccab371a7910cb22904c8cae26c6037fa59e67ad252bb6'),
    ('en', '4f1d21a8f7533177d0b32911ef564d65df0041da5c726d783a186fcf542d5977'),
    ('es', '33c033fdfd6ade8b9ee4cf5ce0a6e3524421eb354221ebcb19474cffdbc9c821'),
    ('fr', 'abc381e8df86b50166cdfe71134b0913a32b6929308cb7fa28b62ad5d3c7401d'),
    ('it', '453701005e44eb8103cfd22e10e5f34a80e088a3245bf7d8d13faf46bcc2696b'),
    ('nl', '2c0e08dbded948e6a7dc95c89f12f450cd74d401f64e9f7b3bdd9053806e80bd'),
    ('pl', '4714ea25cdd4a8b7f8ff99d49c76500eb1a72c24f0a5e0a6e2d055cfe0f245e5'),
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
