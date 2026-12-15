import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomeo/engine/mirage_result.dart';
import 'package:nomeo/ui/label_overlay.dart';
import 'package:nomeo/ui/word_sheet.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: child),
      ),
    ),
  );

  testWidgets('tapping a sticker only reports the tap; it has no save action', (
    tester,
  ) async {
    var taps = 0;
    await pump(
      tester,
      WordSticker(name: 'Tasse', selected: false, onTap: () => taps++),
    );
    await tester.tap(find.text('Tasse'));
    expect(taps, 1);
    expect(find.byIcon(Icons.bookmark_add_outlined), findsNothing);
  });

  testWidgets('the card speaks on tap; only the button saves', (tester) async {
    var speaks = 0, saves = 0;
    await pump(
      tester,
      WordSheet(
        name: 'Tasse',
        details: const ['weiß', 'links'],
        onSpeak: () => speaks++,
        onSave: () => saves++,
        onClose: () {},
      ),
    );
    await tester.tap(find.text('Tasse'));
    await tester.tap(find.byTooltip('Say it'));
    expect((speaks, saves), (2, 0));
    await tester.tap(find.text('Save word'));
    expect((speaks, saves), (2, 1));
  });

  testWidgets('a saved word shows "Saved to My words"', (tester) async {
    await pump(
      tester,
      WordSheet(
        name: 'Tasse',
        saved: true,
        onSpeak: () {},
        onSave: () {},
        onClose: () {},
      ),
    );
    expect(find.text('Saved to My words'), findsOneWidget);
    expect(find.text('Save word'), findsNothing);
  });

  testWidgets('swiping the card down closes it', (tester) async {
    var closed = 0;
    await pump(
      tester,
      WordSheet(
        name: 'Tasse',
        onSpeak: () {},
        onSave: () {},
        onClose: () => closed++,
      ),
    );
    await tester.drag(find.text('Tasse'), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(closed, 1);
  });

  testWidgets('a long word and many tags fit a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const tags = [
      'weiß',
      'gefleckt',
      'aus Edelstahl',
      'geschlossen',
      'glänzend',
      'links unten',
      'groß',
    ];
    await pump(
      tester,
      WordSheet(
        name: 'Kühlschranktür',
        details: tags,
        onSpeak: () {},
        onSave: () {},
        onClose: () {},
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Kühlschranktür'), findsOneWidget);
    for (final t in tags) {
      expect(find.text(t), findsOneWidget);
    }
    final word = tester.getRect(find.text('Kühlschranktür'));
    final speaker = tester.getRect(find.byTooltip('Say it'));
    expect(word.right, lessThanOrEqualTo(speaker.left));
    expect(tester.getSize(find.byType(FilledButton)).height, 52);
  });

  test('a landscape gallery photo maps stickers onto a portrait screen', () {
    // 4:3 landscape, BoxFit.cover on 400×800: scaled to 1066.7×800, centred.
    final m = CoverMapping(const Size(4000, 3000), const Size(400, 800));
    final centre = m.point(const Offset(0.5, 0.5));
    expect(centre.dx, closeTo(200, 1e-9));
    expect(centre.dy, closeTo(400, 1e-9));
    final r = m.rect(const Rect.fromLTRB(0.375, 0, 0.625, 1));
    expect(r.left, closeTo(200 - 1066.67 / 8, 0.01));
    expect(r.width, closeTo(1066.67 / 4, 0.01));
    expect(r.top, 0);
    expect(r.bottom, 800);
  });

  group('tapping objects', () {
    // On a 400×800 view with a square 800×800 frame (cover: 800×800 shown,
    // 200 px cropped off each side), a big table and a small cup on it.
    const frame = Size(800, 800);
    const table = MirageObject(
      name: 'Tisch',
      box: Rect.fromLTRB(0.3, 0.3, 0.7, 0.7),
      outline: [],
      score: 1,
    );
    const cup = MirageObject(
      name: 'Tasse',
      box: Rect.fromLTRB(0.45, 0.45, 0.6, 0.6),
      outline: [],
      score: 1,
    );

    Future<List<int>> overlay(
      WidgetTester tester,
      List<MirageObject> labels,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final taps = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: LabelOverlay(
            labels: labels,
            frameSize: frame,
            selected: null,
            onTap: taps.add,
          ),
        ),
      );
      return taps;
    }

    testWidgets('a tap just outside a small sticker, within 48 dp, picks it', (
      tester,
    ) async {
      final taps = await overlay(tester, const [cup]);
      final pill = tester.getRect(find.byType(WordSticker));
      expect(pill.height, lessThan(40));
      // 6 dp above the pill: outside it, on no object.
      await tester.tapAt(Offset(pill.center.dx, pill.top - 6));
      expect(taps, [0]);
      // Far away on nothing: no pick.
      await tester.tapAt(const Offset(30, 700));
      expect(taps, [0]);
    });

    testWidgets('a tap inside an outline away from its sticker picks it; the '
        'smallest object wins', (tester) async {
      final taps = await overlay(tester, const [table, cup]);
      // Screen x = image x × 800 − 200; the table spans 40–360 × 240–560,
      // the cup 160–280 × 360–480.
      final stickers = tester
          .getRect(find.byType(WordSticker).first)
          .expandToInclude(tester.getRect(find.byType(WordSticker).last));
      bool far(Offset p) => !stickers.inflate(48).contains(p);
      // The table's bottom-left corner, away from both stickers.
      const onTable = Offset(50, 550);
      expect(far(onTable), isTrue);
      await tester.tapAt(onTable);
      expect(taps, [0]);
      // The cup's bottom-right corner: inside both outlines; the cup wins.
      const onCup = Offset(275, 475);
      expect(far(onCup), isTrue);
      await tester.tapAt(onCup);
      expect(taps, [0, 1]);
    });
  });

  test('a low object\'s sticker and ring stay above the bottom bar', () {
    // A 393×852 phone, the shutter row taking the bottom 186 dp.
    const area = Rect.fromLTRB(0, 111, 393, 666);
    const pill = Size(90, 31);
    final low = placeSticker(const Offset(380, 830), pill, area);
    expect(area.contains(low.ring), isTrue);
    expect(low.bounds.bottom, lessThanOrEqualTo(area.bottom));
    expect(low.pill.right, lessThanOrEqualTo(area.right));
    // It still points at the object: straight above it, at the edge.
    expect(low.ring.dy, closeTo(area.bottom - 6, 1e-9));
    final high = placeSticker(const Offset(20, 40), pill, area);
    expect(high.pill.top, greaterThanOrEqualTo(area.top));
    expect(high.pill.left, greaterThanOrEqualTo(area.left));
    // One in the free band stays on its object.
    expect(
      placeSticker(const Offset(200, 400), pill, area).ring,
      const Offset(200, 400),
    );
  });
}
