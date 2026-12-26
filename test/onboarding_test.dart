import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomeo/engine/mirage_engine.dart';
import 'package:nomeo/main.dart';
import 'package:nomeo/onboarding/guide.dart';
import 'package:nomeo/onboarding/onboarding.dart';
import 'package:nomeo/settings.dart';
import 'package:nomeo/ui/camera_screen.dart';

/// A phone-sized portrait screen.
void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 852) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  // Mirage never finishes loading here; the screens must not need it.
  final mirage = Completer<MirageEngine>().future;
  Settings settings({bool onboarded = false}) => Settings(
    File(
      '${Directory.systemTemp.path}/nomeo-test-${DateTime.now().microsecondsSinceEpoch}.json',
    ),
    onboarded: onboarded,
  );

  group('onboarding gate', () {
    testWidgets('a fresh install opens Welcome, not the camera', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(NomeoApp(settings: settings(), mirage: mirage));
      expect(
        find.text('Learn a language by looking around you'),
        findsOneWidget,
      );
      expect(find.byType(CameraScreen), findsNothing);
    });

    testWidgets('once onboarded, the app opens on the camera', (tester) async {
      phone(tester);
      await tester.pumpWidget(
        NomeoApp(settings: settings(onboarded: true), mirage: mirage),
      );
      expect(find.byType(Onboarding), findsNothing);
      expect(find.byType(CameraScreen), findsOneWidget);
    });

    testWidgets(
      'welcome → I speak → language → camera saves both and lands on the camera',
      (tester) async {
        phone(tester);
        final s = settings();
        await tester.pumpWidget(NomeoApp(settings: s, mirage: mirage));
        await tester.tap(find.text('Get started'));
        await tester.pumpAndSettle();
        // Preset from the phone (English here); only Mirage's languages.
        expect(find.text('I speak…'), findsOneWidget);
        expect(find.text('Português'), findsNothing);
        await tester.tap(find.text('Italiano'));
        await tester.pump();
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(find.text('I’m learning…'), findsOneWidget);
        expect(find.text('chat'), findsOneWidget);
        // Nothing picked yet: Continue waits for a choice.
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        await tester.tap(find.text('Français'));
        await tester.pump();
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(find.text('Allow camera'), findsOneWidget);
        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
        expect((s.onboarded, s.language, s.speaks), (true, 'fr', 'it'));
        expect(find.byType(CameraScreen), findsOneWidget);
        // "Not now" leaves the camera off and offers the gallery.
        expect(find.text('Pick a photo'), findsOneWidget);
        expect(find.text('Open settings'), findsOneWidget);
      },
    );
  });

  testWidgets(
    'the camera top bar changes the one language, and there is no DE button',
    (tester) async {
      phone(tester);
      final s = settings(onboarded: true)..language = 'de';
      await tester.pumpWidget(NomeoApp(settings: s, mirage: mirage));
      expect(find.text('DE'), findsNothing);
      await tester.tap(find.byTooltip('Language: Deutsch'));
      await tester.pumpAndSettle();
      expect(find.text('I’m learning…'), findsOneWidget);
      // Plain rows here: the cat examples belong to onboarding.
      expect(find.text('chat'), findsNothing);
      await tester.tap(find.text('Français'));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(s.language, 'fr');
      expect(find.byTooltip('Language: Français'), findsOneWidget);
    },
  );

  testWidgets('the language page changes "I speak" and opens About', (
    tester,
  ) async {
    phone(tester);
    final s = settings(onboarded: true)
      ..language = 'de'
      ..speaks = 'en';
    await tester.pumpWidget(NomeoApp(settings: s, mirage: mirage));
    await tester.tap(find.byTooltip('Language: Deutsch'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('I speak'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I speak'));
    await tester.pumpAndSettle();
    expect(find.text('I speak…'), findsOneWidget);
    // Not the language being learned.
    expect(find.text('Deutsch'), findsNothing);
    expect(find.text('Português'), findsNothing);
    await tester.tap(find.text('Nederlands'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(s.speaks, 'nl');
    // The "I speak" row shows it.
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('I speak'),
          matching: find.byType(InkWell),
        ),
        matching: find.text('Nederlands'),
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('About Nomeo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About Nomeo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('CC BY-SA 4.0'), findsOneWidget);
  });

  group('tips', () {
    Tip? tip({
      bool tipsDone = false,
      bool cameraOn = true,
      bool frozen = false,
      bool busy = false,
      int stickers = 0,
      bool cardOpen = false,
    }) => tipFor(
      tipsDone: tipsDone,
      cameraOn: cameraOn,
      frozen: frozen,
      busy: busy,
      stickers: stickers,
      cardOpen: cardOpen,
    );

    test('go shutter → sticker → save as each step is done', () {
      expect(tip(), Tip.shutter);
      expect(tip(frozen: true, busy: true), isNull);
      expect(tip(frozen: true, stickers: 4), Tip.sticker);
      expect(tip(frozen: true, stickers: 4, cardOpen: true), Tip.save);
    });

    test(
      'show nothing once done, with the camera off, or when nothing was found',
      () {
        expect(tip(tipsDone: true), isNull);
        expect(tip(tipsDone: true, frozen: true, stickers: 4), isNull);
        expect(tip(cameraOn: false), isNull);
        expect(tip(frozen: true, stickers: 0), isNull);
      },
    );

    testWidgets('Skip tips calls back from the bubble', (tester) async {
      final target = GlobalKey();
      var skipped = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                Center(child: SizedBox.square(key: target, dimension: 76)),
                CoachMark(
                  target: target,
                  text: 'Point at something and tap the shutter',
                  step: 'Tip 1 of 3',
                  onSkip: () => skipped++,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Tip 1 of 3'), findsOneWidget);
      await tester.tap(find.text('Skip tips'));
      expect(skipped, 1);
    });
  });

  group('nothing found', () {
    test('only after a finished scan with no stickers', () {
      bool found({
        bool frozen = true,
        bool busy = false,
        bool scanned = true,
        int stickers = 0,
      }) => nothingFound(
        frozen: frozen,
        busy: busy,
        scanned: scanned,
        stickers: stickers,
      );
      expect(found(), isTrue);
      expect(found(stickers: 2), isFalse);
      expect(found(busy: true), isFalse);
      expect(found(scanned: false), isFalse);
      expect(found(frozen: false), isFalse);
    });

    testWidgets('offers a sample photo', (tester) async {
      var samples = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NothingFoundCard(onSample: () => samples++)),
        ),
      );
      expect(find.text('Nothing to name here'), findsOneWidget);
      await tester.tap(find.text('Try a sample photo'));
      expect(samples, 1);
    });
  });
}
