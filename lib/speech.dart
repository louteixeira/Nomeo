import 'package:flutter_tts/flutter_tts.dart';

import 'languages.dart';

/// Speaks words with the phone's built-in voices (no network).
class Speech {
  final _tts = FlutterTts();
  String? _locale;

  Future<void> say(String text, Language language) async {
    final locale = await _pickLocale(language);
    if (locale != _locale) {
      await _tts.setLanguage(locale);
      _locale = locale;
    }
    await _tts.setSpeechRate(0.45);
    await _tts.stop();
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

  /// Whether the phone has an offline voice for [language]. Null when it
  /// can't tell (the check exists on Android only).
  Future<bool?> hasVoice(Language language) async {
    try {
      for (final l in language.ttsLocales) {
        if (await _tts.isLanguageInstalled(l) == true) return true;
      }
      return false;
    } catch (_) {
      return null;
    }
  }

  Future<void> stop() => _tts.stop();
}
