import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nomeo/settings.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('settings');
    file = File('${dir.path}/settings.json');
  });
  tearDown(() => dir.delete(recursive: true));

  test(
    'a fresh install has nothing set and learns the first language',
    () async {
      final s = await Settings.load(file);
      expect((s.onboarded, s.language, s.tipsDone), (false, null, false));
      expect(s.learning.code, 'de');
    },
  );

  test('round-trips through settings.json, leaving no temp file', () async {
    final s = await Settings.load(file)
      ..onboarded = true
      ..language = 'pl'
      ..speaks = 'fr'
      ..tipsDone = true;
    await s.save();
    final again = await Settings.load(file);
    expect(
      (again.onboarded, again.language, again.tipsDone),
      (true, 'pl', true),
    );
    expect(again.learning.name, 'Polski');
    expect(again.speaks, 'fr');
    expect(dir.listSync().map((f) => f.uri.pathSegments.last), [
      'settings.json',
    ]);
  });

  test('a corrupt file reads as a fresh install', () async {
    await file.writeAsString('{not json');
    final s = await Settings.load(file);
    expect(s.onboarded, false);
  });

  group('main language', () {
    Settings s({String? language, String? speaks}) =>
        Settings(file, language: language, speaks: speaks);

    test('is the phone\'s until picked', () {
      expect(s(language: 'de').mainLanguage('it').code, 'it');
      expect(s(language: 'de', speaks: 'fr').mainLanguage('it').code, 'fr');
    });

    test('a phone language Nomeo can\'t translate into gives English', () {
      expect(s(language: 'de').mainLanguage('ja').code, 'en');
      expect(s(language: 'de').mainLanguage('pt').code, 'en');
    });

    test('is never the language being learned', () {
      expect(s(language: 'en').mainLanguage('en').code, 'de');
      expect(s(language: 'fr', speaks: 'fr').mainLanguage('fr').code, 'en');
    });
  });
}
