import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomeo/ui/label_overlay.dart';
import 'package:nomeo/ui/word_sheet.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(home: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: child))));

  testWidgets('tapping a sticker only reports the tap; it has no save action',
      (tester) async {
    var taps = 0;
    await pump(tester, WordSticker(name: 'Tasse', selected: false, onTap: () => taps++));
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
      WordSheet(name: 'Tasse', saved: true, onSpeak: () {}, onSave: () {}, onClose: () {}),
    );
    expect(find.text('Saved to My words'), findsOneWidget);
    expect(find.text('Save word'), findsNothing);
  });

  testWidgets('swiping the card down closes it', (tester) async {
    var closed = 0;
    await pump(
      tester,
      WordSheet(name: 'Tasse', onSpeak: () {}, onSave: () {}, onClose: () => closed++),
    );
    await tester.drag(find.text('Tasse'), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(closed, 1);
  });

  testWidgets('a long word and many tags fit a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const tags = ['weiß', 'gefleckt', 'aus Edelstahl', 'geschlossen', 'glänzend', 'links unten', 'groß'];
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
}
