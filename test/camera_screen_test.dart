import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomeo/engine/mirage_engine.dart';
import 'package:nomeo/engine/mirage_result.dart';
import 'package:nomeo/glossary.dart';
import 'package:nomeo/glossary_assets.dart';
import 'package:nomeo/main.dart';
import 'package:nomeo/settings.dart';
import 'package:nomeo/ui/label_overlay.dart';
import 'package:nomeo/ui/word_sheet.dart';
import 'package:nomeo/words/word_store.dart';

/// Sees one floor in every photo, named in the language asked for.
class FakeEngine implements MirageEngine {
  /// The language of every scan, in order.
  final scans = <String>[];

  /// Scans in this language fail.
  String? failing;

  /// Scans in English wait for this, when set.
  Completer<void>? englishGate;

  @override
  int get loadMs => 1;

  @override
  void dispose() {}

  @override
  Future<ScanResult> describeJpeg(
    Uint8List jpeg, {
    Map<String, Object?> options = kDefaultDescribeOptions,
    String? language,
  }) async {
    final code = language ?? 'en';
    scans.add(code);
    if (code == failing) throw MirageException('scan failed');
    if (code == 'en') await englishGate?.future;
    return ScanResult(
      scan: MirageScan(
        raw: '{}',
        caption: null,
        objects: [
          MirageObject(
            name: const {'de': 'Boden', 'fr': 'sol'}[code] ?? 'floor',
            score: 1,
            box: const Rect.fromLTRB(0.3, 0.3, 0.7, 0.6),
            outline: const [],
          ),
        ],
      ),
      frameWidth: 100,
      frameHeight: 200,
      convertMs: 1,
      modelMs: 1,
    );
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakePicker extends ImagePickerPlatform {
  FakePicker(this.path);
  final String path;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => XFile(path);
}

void main() {
  late Directory dir;
  late FakeEngine engine;
  late Settings settings;

  // The app keeps loaded glossaries. Loaded first inside one test, they would
  // belong to that test's fake clock and never arrive in the next.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Future.wait([loadGlossary('de'), loadGlossary('fr'), loadGlossary('en')]);
  });

  setUp(() {
    dir = Directory.systemTemp.createTempSync('camera');
    engine = FakeEngine();
    settings = Settings(
      File('${dir.path}/settings.json'),
      onboarded: true,
      language: 'de',
      speaks: 'en',
      tipsDone: true,
    );
  });
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows keeps a file that is still being written.
    }
  });

  /// Lets real work (files, isolates) and frames go on until [done].
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue, reason: 'timed out');
    // Finish page transitions; the waiting bar never settles.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  bool shows(Finder f) => f.evaluate().isNotEmpty;
  WordSheet card(WidgetTester tester) =>
      tester.widget<WordSheet>(find.byType(WordSheet));

  /// Opens the app and picks a photo; its stickers are up.
  Future<void> scanPhoto(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final messenger = tester.binding.defaultBinaryMessenger;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    const tts = MethodChannel('flutter_tts');
    messenger
      ..setMockMethodCallHandler(paths, (_) async => dir.path)
      ..setMockMethodCallHandler(tts, (_) async => 1);
    final photo = File('${dir.path}/photo.jpg')
      ..writeAsBytesSync(img.encodeJpg(img.Image(width: 100, height: 200)));
    final picker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = FakePicker(photo.path);
    addTearDown(() => ImagePickerPlatform.instance = picker);

    await tester.pumpWidget(
      NomeoApp(settings: settings, mirage: Future.value(engine)),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Pick from gallery'));
    await until(tester, () => shows(find.byType(WordSticker)));
  }

  Future<void> openCard(WidgetTester tester) async {
    // The overlay handles taps itself, so the sticker is no hit target.
    await tester.tap(find.byType(WordSticker).first, warnIfMissed: false);
    await until(tester, () => shows(find.byType(WordSheet)));
  }

  Future<void> openLanguagePage(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Language: Deutsch'));
    await until(tester, () => shows(find.text('I’m learning…')));
  }

  testWidgets('"I speak" changed, then the back button: both scans run again', (
    tester,
  ) async {
    await scanPhoto(tester);
    expect(engine.scans, ['de', 'en']);

    await openLanguagePage(tester);
    await tester.ensureVisible(find.text('I speak'));
    await tester.pump();
    await tester.tap(find.text('I speak'));
    await until(tester, () => shows(find.text('I speak…')));
    await tester.tap(find.text('Français'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await until(tester, () => !shows(find.text('I speak…')));
    await tester.tap(find.byType(BackButton));
    await until(tester, () => engine.scans.length == 4);
    expect(engine.scans, ['de', 'en', 'de', 'fr']);

    await openCard(tester);
    await until(tester, () => !card(tester).translating);
    expect(card(tester).translation, const Translation('sol'));
  });

  testWidgets('a failed re-scan leaves the old stickers their translations', (
    tester,
  ) async {
    await scanPhoto(tester);
    engine.failing = 'fr';
    await openLanguagePage(tester);
    await tester.tap(find.text('Français'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await until(tester, () => engine.scans.last == 'fr');

    await openCard(tester);
    await until(tester, () => !card(tester).translating);
    expect(card(tester).name, 'Boden');
    expect(card(tester).translation, const Translation('floor'));
  });

  testWidgets('a word saved during the second scan gets its translation', (
    tester,
  ) async {
    final gate = engine.englishGate = Completer<void>();
    await scanPhoto(tester);
    await openCard(tester);
    expect(card(tester).translating, isTrue);
    await tester.tap(find.text('Save word'));
    await until(tester, () => shows(find.text('Saved to My words')));

    Future<WordCard> stored() async => (await tester.runAsync(
      () async =>
          (await WordStore.open(Directory('${dir.path}/words'))).cards('de'),
    ))!.single;
    expect((await stored()).translation, isNull);

    // The photo is gone by the time the scan is done.
    await tester.tap(find.byTooltip('Back to camera'));
    await tester.pump();
    gate.complete();
    // Read once at the end: an open words.json blocks its own replacement
    // on Windows.
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    final word = await stored();
    expect(word.translation?.text, 'floor');
    expect(word.translation?.language, 'en');
    expect(word.pictures.single.translation?.text, 'floor');
  });
}
