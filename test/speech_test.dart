import 'package:flutter_test/flutter_test.dart';
import 'package:nomeo/speech.dart';

Map<String, String> voice(
  String locale, {
  bool network = false,
  String features = '',
}) => {
  'name': 'v',
  'locale': locale,
  'network_required': network ? '1' : '0',
  'features': features,
};

void main() {
  test(
    'one downloaded German voice is enough, whatever the first one says',
    () {
      // João's phone: the first de-DE voice isn't downloaded, another is.
      final voices = [
        voice('de-DE', features: 'networkTimeoutMs\tnotInstalled'),
        voice('de-DE', network: true),
        voice('de-DE', features: 'networkTimeoutMs'),
      ];
      expect(hasOfflineVoice(voices, 'de'), isTrue);
    },
  );

  test('any region counts', () {
    expect(hasOfflineVoice([voice('de-AT')], 'de'), isTrue);
    expect(hasOfflineVoice([voice('de_CH')], 'de'), isTrue);
    expect(hasOfflineVoice([voice('dek-XX')], 'de'), isFalse);
  });

  test('missing only when every voice in the language is network-only or not downloaded', () {
    final voices = [
      voice('pl-PL', features: 'notInstalled'),
      voice('pl-PL', network: true),
      voice('en-US'),
    ];
    expect(hasOfflineVoice(voices, 'pl'), isFalse);
  });

  test('an engine with no voice at all in the language is missing it', () {
    expect(hasOfflineVoice([voice('en-US')], 'de'), isFalse);
  });

  test('unsure means no notice', () {
    expect(hasOfflineVoice(null, 'de'), isNull);
    expect(hasOfflineVoice(const [], 'de'), isNull);
    // iOS-style maps without the Android fields.
    expect(
      hasOfflineVoice([
        {'name': 'Anna', 'locale': 'de-DE'},
      ], 'de'),
      isNull,
    );
  });
}
