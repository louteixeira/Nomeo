import 'package:flutter_tts/flutter_tts.dart';

import 'languages.dart';

/// Speaks words with the phone's built-in voices (no network).
class Speech {
  final _tts = FlutterTts();
  String? _locale;

  /// Counts calls, so a word whose voice was still loading isn't spoken after
  /// [stop] or a newer word.
  int _call = 0;

  Future<void> say(String text, Language language) async {
    final call = ++_call;
    final locale = await _pickLocale(language);
    if (locale != _locale) {
      await _tts.setLanguage(locale);
      _locale = locale;
    }
    await _tts.setSpeechRate(0.45);
    if (call != _call) return;
    await _tts.stop();
    if (call != _call) return;
    await _tts.speak(text);
  }

  Future<String> _pickLocale(Language language) async {
    for (final l in language.ttsLocales) {
      try {
        if (await _tts.isLanguageAvailable(l) == true) return l;
      } catch (_) {
        // Some engines don't implement the check; fall through.
      }
    }
    return language.ttsLocales.first;
  }

  /// Whether the phone has a downloaded voice for [language]. Null when it
  /// can't tell (no voice list, or not Android): then no notice shows.
  Future<bool?> hasVoice(Language language) async {
    try {
      return hasOfflineVoice(await _tts.getVoices, language.code);
    } catch (_) {
      return null;
    }
  }

  Future<void> stop() async {
    _call++;
    await _tts.stop();
  }
}

/// Reads flutter_tts's `getVoices` list on Android (maps with `locale`,
/// `network_required` and tab-separated `features`): true when any voice in
/// [code] (`de`, `de-DE`, `de_AT`…) works offline and is downloaded, false
/// when none does, null when the list can't tell (empty, or not Android's).
///
/// The plugin's own `isLanguageInstalled` checks only the first `de-DE`
/// voice, so one variant not downloaded read as "no German voice".
bool? hasOfflineVoice(Object? voices, String code) {
  if (voices is! List) return null;
  var android = false;
  for (final v in voices) {
    // Without these fields (another platform) we can't tell.
    if (v is! Map || v['network_required'] == null || v['features'] == null) {
      continue;
    }
    android = true;
    final locale = '${v['locale'] ?? ''}'.toLowerCase().replaceAll('_', '-');
    if (locale != code && !locale.startsWith('$code-')) continue;
    final features = '${v['features']}'.split('\t');
    if (v['network_required'] != '1' && !features.contains('notInstalled')) {
      return true;
    }
  }
  return android ? false : null;
}
