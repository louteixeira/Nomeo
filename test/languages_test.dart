import 'package:flutter_test/flutter_test.dart';
import 'package:nomeo/languages.dart';

void main() {
  test('offers Mirage\'s 7 languages', () {
    expect(languages.map((l) => l.code), ['de', 'fr', 'es', 'it', 'nl', 'pl', 'en']);
  });
}
