import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'languages.dart';

/// What the app remembers between launches: whether onboarding is done, the
/// language being learned, the reader's own language and whether the
/// first-run tips are done.
/// Kept as `settings.json` in the support directory and replaced atomically
/// (written aside, then renamed), like the word store.
class Settings {
  Settings(
    this.file, {
    this.onboarded = false,
    this.language,
    this.speaks,
    this.tipsDone = false,
  });

  final File file;
  bool onboarded;

  /// Code of the language being learned (`de`, `fr`…), once picked.
  String? language;

  /// Code of the reader's own language, the one translations are shown in
  /// (`en`, `de`…), once picked; until then the phone's.
  String? speaks;
  bool tipsDone;

  Future<void> _queue = Future.value();

  /// Reads [file], or `settings.json` in the support directory. A missing or
  /// unreadable file gives the defaults (a fresh install).
  static Future<Settings> load([File? file]) async {
    file ??= File(
      '${(await getApplicationSupportDirectory()).path}/settings.json',
    );
    try {
      final j = (jsonDecode(await file.readAsString()) as Map)
          .cast<String, Object?>();
      return Settings(
        file,
        onboarded: j['onboarded'] == true,
        language: j['language'] as String?,
        speaks: j['speaks'] as String?,
        tipsDone: j['tipsDone'] == true,
      );
    } catch (_) {
      return Settings(file);
    }
  }

  /// The saved language, or the first one Nomeo offers.
  Language get learning => languages.firstWhere(
    (l) => l.code == language,
    orElse: () => languages.first,
  );

  /// The language translations are shown in: the saved one, else the
  /// phone's ([phone]) when Nomeo has it, else English; never the language
  /// being learned (then English, or German for someone learning English).
  Language mainLanguage(String phone) {
    for (final code in [speaks, phone, 'en', 'de']) {
      final l = mainLanguages.where((l) => l.code == code).firstOrNull;
      if (l != null && l.code != language) return l;
    }
    throw StateError('unreachable');
  }

  Map<String, Object?> toJson() => {
    'onboarded': onboarded,
    'language': language,
    'speaks': speaks,
    'tipsDone': tipsDone,
  };

  /// Writes the current values; writes run one at a time.
  Future<void> save() {
    final json = jsonEncode(toJson());
    final result = _queue.then((_) async {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(json, flush: true);
      await tmp.rename(file.path);
    });
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }
}
